package cfaccess

import (
	"encoding/base64"
	"encoding/json"
	"fmt"
	"time"
)

// signingAlg is PINNED rather than read from the token. See
// ErrUnsupportedAlgorithm for why that is the single most important line in this
// package.
const signingAlg = "RS256"

// Claims is a verified Cloudflare Access assertion.
//
// Only the fields a consumer on this estate has a use for. Everything else in
// the payload is ignored rather than echoed onward: a shared verifier that hands
// back the whole claim set invites a caller to trust a field nothing checked.
type Claims struct {
	// Email is the identity Cloudflare authenticated. Services that mint a
	// session key off this; require it with Config.RequireEmail.
	Email string
	// Subject is the Access `sub`, stable per user per application.
	Subject string
	// Issuer is the verified issuer, always https://<team domain>.
	Issuer string
	// Audience is every AUD tag the token carries, not just the one that
	// matched. A consumer with several Access applications can tell which.
	Audience []string
	// Expires, NotBefore and IssuedAt are zero when the claim was absent —
	// except Expires, which is never zero because an absent exp is an error.
	Expires   time.Time
	NotBefore time.Time
	IssuedAt  time.Time

	// Kind and CommonName are set only when Config.RequirePrincipal is on (Kind is
	// PrincipalNone otherwise). Kind is PrincipalPerson when the assertion named
	// an email, PrincipalService when it named a common_name; CommonName is set
	// only for the latter.
	Kind       PrincipalKind
	CommonName string

	// OAuth is set when the assertion carries an `oauth` claim, which Cloudflare
	// adds for a Managed OAuth client and not for a browser (SERV-477). Nil means
	// the claim was absent or null. It changes no verification outcome: a consumer
	// that treats a browser session differently from a client's reads it.
	OAuth *OAuthClient
}

// OAuthClient is the Managed OAuth client an assertion was issued to. A field is
// empty when the claim did not carry it as a string: the presence of the claim,
// not its contents, is what says the caller is a client.
type OAuthClient struct {
	// ClientID changes with every dynamic registration, so don't pin it.
	ClientID    string
	RedirectURI string
}

// oauthClient reads the raw `oauth` claim. Whatever shape it has, being there
// counts: a consumer refusing clients must not be opened by one it can't parse.
func oauthClient(raw json.RawMessage) *OAuthClient {
	if len(raw) == 0 || string(raw) == "null" {
		return nil
	}
	var fields map[string]any
	_ = json.Unmarshal(raw, &fields)
	id, _ := fields["client_id"].(string)
	uri, _ := fields["client_redirect_uri"].(string)
	return &OAuthClient{ClientID: id, RedirectURI: uri}
}

// PrincipalKind says what sort of caller an assertion identifies. It is the
// zero value unless Config.RequirePrincipal is set.
type PrincipalKind string

const (
	// PrincipalNone is the zero value: principal mode was not requested.
	PrincipalNone PrincipalKind = ""
	// PrincipalPerson is an assertion carrying an email and no common_name.
	PrincipalPerson PrincipalKind = "person"
	// PrincipalService is an assertion carrying a common_name and no email.
	PrincipalService PrincipalKind = "service"
)

// audience is a JWT `aud`, which RFC 7519 allows to be either a single string or
// an array of strings. Cloudflare emits an array today; accepting both is two
// lines and removes a class of "worked until it didn't".
type audience []string

func (a *audience) UnmarshalJSON(b []byte) error {
	var one string
	if err := json.Unmarshal(b, &one); err == nil {
		*a = audience{one}
		return nil
	}
	var many []string
	if err := json.Unmarshal(b, &many); err != nil {
		return fmt.Errorf("aud is neither a string nor an array of strings")
	}
	*a = many
	return nil
}

// intersects reports whether the token's audiences include any of want.
//
// An EMPTY want matches nothing, and that is load-bearing: it is the difference
// between "this service accepts no application" and "this service accepts every
// application". Callers must reject an empty want before getting here
// (ErrNoAudienceConfigured); this is the second line of defence.
func (a audience) intersects(want []string) bool {
	for _, w := range want {
		if w == "" {
			continue
		}
		for _, got := range a {
			if got == w {
				return true
			}
		}
	}
	return false
}

type joseHeader struct {
	Alg string `json:"alg"`
	Kid string `json:"kid"`
}

type accessClaims struct {
	Iss   string   `json:"iss"`
	Aud   audience `json:"aud"`
	Exp   int64    `json:"exp"`
	Nbf   int64    `json:"nbf"`
	Iat   int64    `json:"iat"`
	Sub   string   `json:"sub"`
	Email string   `json:"email"`
	// CommonName is the service-token principal (Cloudflare's `common_name`),
	// read only to implement Config.RequirePrincipal.
	CommonName string `json:"common_name"`
	// OAuth is kept raw, so an unexpected shape can't fail verification.
	OAuth json.RawMessage `json:"oauth"`
}

// decodeSegment decodes one JOSE segment. Base64URL WITHOUT padding is what the
// spec requires (RFC 7515 §2), and RawURLEncoding is the encoder that rejects
// padding rather than tolerating it — a token that only decodes under a laxer
// encoder is a malformed token.
func decodeSegment(s string) ([]byte, error) {
	b, err := base64.RawURLEncoding.DecodeString(s)
	if err != nil {
		return nil, fmt.Errorf("not base64url: %w", err)
	}
	return b, nil
}
