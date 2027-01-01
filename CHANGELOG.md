# Changelog

## [4.49.0](https://github.com/Einlanzerous/construct-server/compare/v4.48.0...v4.49.0) (2027-01-01)


### Features

* **ansible:** have the dev prober watch Paquebot and Satlink (SERV-587) ([#423](https://github.com/Einlanzerous/construct-server/issues/423)) ([08a70f3](https://github.com/Einlanzerous/construct-server/commit/08a70f3a73923bc58f50c6d61bcf4ec87d4bac4f))
* **argosy:** serve both media libraries from the 12 TB disk (SERV-601) ([#429](https://github.com/Einlanzerous/construct-server/issues/429)) ([9fc4901](https://github.com/Einlanzerous/construct-server/commit/9fc49014026cebc5618bd7bf46dc2166e18319e0))
* **backup:** give Alembic's triage table a dump of its own (SERV-499) ([#425](https://github.com/Einlanzerous/construct-server/issues/425)) ([4300fcb](https://github.com/Einlanzerous/construct-server/commit/4300fcbea5475b81a9a5eebf43d51b9bdcf90573))
* **catenary:** let a signed-in person add a device (SERV-535) ([#403](https://github.com/Einlanzerous/construct-server/issues/403)) ([84b1aa3](https://github.com/Einlanzerous/construct-server/commit/84b1aa329cf4ecec04ca7bb0110005b3ef4cb598))
* **db:** give Freeboard a database and login in postgres-private (FRBD-71) ([#407](https://github.com/Einlanzerous/construct-server/issues/407)) ([c062196](https://github.com/Einlanzerous/construct-server/commit/c062196fbd652ffda5af4254aacc073e005ac6be))
* **dev:** run Satlink in the dev tier (SERV-590) ([#420](https://github.com/Einlanzerous/construct-server/issues/420)) ([4cbc50d](https://github.com/Einlanzerous/construct-server/commit/4cbc50dad3fa07b8a50828d75f96ec1ae7f92960))
* **freeboard:** run Freeboard behind an owner-only address (FRBD-29) ([#408](https://github.com/Einlanzerous/construct-server/issues/408)) ([8adadbb](https://github.com/Einlanzerous/construct-server/commit/8adadbb51b51afd284574528996e831a769aceaf))
* **mcp-gateway:** every MCP goes through heitan, and CI holds it (SERV-539) ([#399](https://github.com/Einlanzerous/construct-server/issues/399)) ([e72fb67](https://github.com/Einlanzerous/construct-server/commit/e72fb679b3adf9f555b3be20899104fa8aa06482))
* **paquebot:** give Paquebot its Microsoft app ID (PAQ-58) ([#406](https://github.com/Einlanzerous/construct-server/issues/406)) ([26106b6](https://github.com/Einlanzerous/construct-server/commit/26106b68d24426a7a615ed29f8e07292a03e0bb2))
* **paquebot:** open paquebot.zerogravity.industries to its owner only (PAQ-30) ([#405](https://github.com/Einlanzerous/construct-server/issues/405)) ([be420eb](https://github.com/Einlanzerous/construct-server/commit/be420eb6569b5120ed325a894b19898882488d05))
* **promote:** route promotes to their own gate and let Switchyard's App answer one (SERV-441) ([#397](https://github.com/Einlanzerous/construct-server/issues/397)) ([1c5f199](https://github.com/Einlanzerous/construct-server/commit/1c5f1990ca79a1a75ecd8b2825b0ea67a4b0741b))
* **runner:** keep runners up when a job runs out of memory (SERV-569) ([#401](https://github.com/Einlanzerous/construct-server/issues/401)) ([0850c45](https://github.com/Einlanzerous/construct-server/commit/0850c451af888f753af44423d094a8326c79acf6))
* **scripts:** add assert-healthy --failed-out (SERV-566) ([#424](https://github.com/Einlanzerous/construct-server/issues/424)) ([4a476e3](https://github.com/Einlanzerous/construct-server/commit/4a476e3fea597e628884c3fe0628a36d043fbd40))
* **traefik:** let the Catenary app load pictures, upload and preview links (SERV-580) ([#404](https://github.com/Einlanzerous/construct-server/issues/404)) ([6ca2afb](https://github.com/Einlanzerous/construct-server/commit/6ca2afb2e2acb28841a5b344e2495bdd85f5570e))


### Bug Fixes

* **base-images:** keep the host's git config away from the publisher (SERV-373) ([#427](https://github.com/Einlanzerous/construct-server/issues/427)) ([22263e1](https://github.com/Einlanzerous/construct-server/commit/22263e1987ba0cdcc4e79e083ffe32bcfe667133))
* **base-images:** report an unlisted distroless Debian cycle as UNKNOWN (SERV-358) ([#409](https://github.com/Einlanzerous/construct-server/issues/409)) ([3fc40b6](https://github.com/Einlanzerous/construct-server/commit/3fc40b6acf745f53b72facd54c47b79c18c276b4))
* **deploy:** make assert-healthy survive replacements and fail crash loops (SERV-298, SERV-402, SERV-396) ([#418](https://github.com/Einlanzerous/construct-server/issues/418)) ([bb5a0e0](https://github.com/Einlanzerous/construct-server/commit/bb5a0e01c729e1815874cc59a6d5777d85cf8690))
* **deploy:** production takes numbered releases only, never a branch build (SERV-604) ([#430](https://github.com/Einlanzerous/construct-server/issues/430)) ([509e0a2](https://github.com/Einlanzerous/construct-server/commit/509e0a254379999d25c209991cefc5be0b808fa2))
* **deploy:** restart interlock with postgres, and report a failed Plimsoll gate (SERV-299, SERV-471) ([#417](https://github.com/Einlanzerous/construct-server/issues/417)) ([1c9439e](https://github.com/Einlanzerous/construct-server/commit/1c9439eb7eb13c336a3ee495505982f417e94f96))
* **edge:** make edge-auth-test run again and close the edge check's blind spots (SERV-584, SERV-405) ([#411](https://github.com/Einlanzerous/construct-server/issues/411)) ([20c1baf](https://github.com/Einlanzerous/construct-server/commit/20c1bafc76e703700a0601d56335bc69593e781e))
* **lint-gate:** lint the repo being pushed, not the session's (SERV-325) ([#413](https://github.com/Einlanzerous/construct-server/issues/413)) ([c1ce154](https://github.com/Einlanzerous/construct-server/commit/c1ce15429fe99f08771b4de5bae8922fb9c12dc5))
* **pr-review:** hand the reviewer its ticket and name an API outage as one (SERV-256, SERV-144) ([#410](https://github.com/Einlanzerous/construct-server/issues/410)) ([4ed4249](https://github.com/Einlanzerous/construct-server/commit/4ed4249e47ed1f9f5a6f35f830b36e5cb0fd2d95))
* **satlink:** tell Satlink where a browser reaches Catenary (SATL-221) ([#431](https://github.com/Einlanzerous/construct-server/issues/431)) ([e9a4b4f](https://github.com/Einlanzerous/construct-server/commit/e9a4b4fcdb527481f5000bcd5556a46abc151e1c))
* **traefik:** let the Catenary app register for push on the direct host (SERV-544) ([#400](https://github.com/Einlanzerous/construct-server/issues/400)) ([afa3413](https://github.com/Einlanzerous/construct-server/commit/afa3413b03d28b4a7f1a4a6cfa2e3f41db5b3c6e))
* **traefik:** rotate the access log without cancelling the restart policy (SERV-603) ([#428](https://github.com/Einlanzerous/construct-server/issues/428)) ([23f4905](https://github.com/Einlanzerous/construct-server/commit/23f4905f0188cbc3ee3b5d51eb551aa17f50aea2))
* **wiki:** show mapping-form compose labels on service pages (SERV-390) ([#412](https://github.com/Einlanzerous/construct-server/issues/412)) ([a350c14](https://github.com/Einlanzerous/construct-server/commit/a350c14dbc79ee412015576c3164bd33058febea))

## [4.48.0](https://github.com/Einlanzerous/construct-server/compare/v4.47.0...v4.48.0) (2026-12-29)


### Features

* **alembic:** Chronicle address and agent session for the tier-1 reader (ALMB-53) ([#388](https://github.com/Einlanzerous/construct-server/issues/388)) ([dd651a2](https://github.com/Einlanzerous/construct-server/commit/dd651a286c0f69527489d37b9384d5ac3b1faa5c))
* **catenary:** pass the FCM service account to Catenary (SERV-525) ([#391](https://github.com/Einlanzerous/construct-server/issues/391)) ([61fd18d](https://github.com/Einlanzerous/construct-server/commit/61fd18d8b6e2e0e2f2a8d7d05e668e0f8720b2c8))
* **paquebot:** add Paquebot and its own Postgres to the stack (PAQ-18) ([#396](https://github.com/Einlanzerous/construct-server/issues/396)) ([8ea8d65](https://github.com/Einlanzerous/construct-server/commit/8ea8d651aa0388ebe96e32e5ad4da40d4638b000))
* **purser:** give Purser the two shared Access policies (SERV-511) ([#392](https://github.com/Einlanzerous/construct-server/issues/392)) ([caf3e6f](https://github.com/Einlanzerous/construct-server/commit/caf3e6fb6113cf92c434c7de317f49d710dd4ad8))
* **runner:** one command that sets up a repo's runner (SERV-530) ([#394](https://github.com/Einlanzerous/construct-server/issues/394)) ([056189d](https://github.com/Einlanzerous/construct-server/commit/056189d5d984e007f2cad279b916e462c54a5f3a))
* **switchyard:** pass the Drydock watch settings to Switchyard (SERV-494) ([#390](https://github.com/Einlanzerous/construct-server/issues/390)) ([13f78ea](https://github.com/Einlanzerous/construct-server/commit/13f78ea5e81d8dd50bddcde812d8d024e70b987c))


### Bug Fixes

* **arcus:** pass LOOK_SHARE and OUTFIT_SHARE (SERV-532) ([#395](https://github.com/Einlanzerous/construct-server/issues/395)) ([d33a793](https://github.com/Einlanzerous/construct-server/commit/d33a793a869086bdca04ca65b71fffd77cfaf69d))
* **purser:** lock Arcus to owner-only too (SERV-511) ([#393](https://github.com/Einlanzerous/construct-server/issues/393)) ([3f9684b](https://github.com/Einlanzerous/construct-server/commit/3f9684b80bf0351039a18c0cbf7b9a04e578e59f))

## [4.47.0](https://github.com/Einlanzerous/construct-server/compare/v4.46.0...v4.47.0) (2026-12-26)


### Features

* **alembic:** compose block, Access audience and router (ALMB-10, ALMB-38) ([#385](https://github.com/Einlanzerous/construct-server/issues/385)) ([b49d6e4](https://github.com/Einlanzerous/construct-server/commit/b49d6e49a9863ccad50b7286824060297fc0f574))
* **catenary:** pass the estate ASR token to catenary (CANT-71) ([#374](https://github.com/Einlanzerous/construct-server/issues/374)) ([e29b7b7](https://github.com/Einlanzerous/construct-server/commit/e29b7b72a6bdff6623d8cef6121057f9de871084))
* **cfaccess:** return the oauth claim on verified assertions (SERV-477) ([#377](https://github.com/Einlanzerous/construct-server/issues/377)) ([8f4b28a](https://github.com/Einlanzerous/construct-server/commit/8f4b28a66f86f54fd53ad533a5a8c013ea516c0e))
* **db:** alembic role and database, PUBLIC revoked (ALMB-9) ([#382](https://github.com/Einlanzerous/construct-server/issues/382)) ([37bfdd7](https://github.com/Einlanzerous/construct-server/commit/37bfdd75ab625de9bbdee59cfc2a8bc8061848ff))
* **ollama:** 0.40.25, so embeddinggemma-2 can be pulled (SERV-498) ([#383](https://github.com/Einlanzerous/construct-server/issues/383)) ([1026da6](https://github.com/Einlanzerous/construct-server/commit/1026da626a4450b12ccec0ed4d3ea6bc0b8a2958))
* **plimsoll:** route Plimsoll behind Cloudflare Access (PLIM-159) ([#376](https://github.com/Einlanzerous/construct-server/issues/376)) ([14a37cc](https://github.com/Einlanzerous/construct-server/commit/14a37cc0750ec21d55feb587c4615b34730bbbad))
* **sextant:** pass SEXTANT_OWNER_EMAIL so the MCP listener serves only the owner (SERV-484) ([#379](https://github.com/Einlanzerous/construct-server/issues/379)) ([a61d602](https://github.com/Einlanzerous/construct-server/commit/a61d6029dc3b5ccd418a59d385590e04b5e1371d))
* **sextant:** turn on the MCP write tools with SEXTANT_MCP_WRITE (SERV-486) ([#380](https://github.com/Einlanzerous/construct-server/issues/380)) ([6e68af4](https://github.com/Einlanzerous/construct-server/commit/6e68af44ecba04f150bffed27f8b2f81de686021))
* **wiki:** pages.json manifest with source_changed_at, path as the tier-3 id (SERV-495) ([#387](https://github.com/Einlanzerous/construct-server/issues/387)) ([84b1a63](https://github.com/Einlanzerous/construct-server/commit/84b1a63dc3db3bc3f037284662c19cccf1ad52d1))


### Bug Fixes

* **deploy:** the sextant env guard accepts SEXTANT_UNMARKED_TITLE_COMP_KEEP (SXT-162) ([#386](https://github.com/Einlanzerous/construct-server/issues/386)) ([6a88c22](https://github.com/Einlanzerous/construct-server/commit/6a88c22094f2a1a49df1f0f0504f0837586fd108))
* **plimsoll-llm:** seed the manifests-v2 directory Ollama 0.40 needs (SERV-501) ([#384](https://github.com/Einlanzerous/construct-server/issues/384)) ([65902af](https://github.com/Einlanzerous/construct-server/commit/65902afa6224beca42aafa67ee67a3768e9c4839))
* **uptime-kuma:** retire Uptime Kuma now Satlink posts the alerts (SERV-473) ([#373](https://github.com/Einlanzerous/construct-server/issues/373)) ([6e39725](https://github.com/Einlanzerous/construct-server/commit/6e397251bd60a7ba2b6092ff13d5dacb38495ca2))

## [4.46.0](https://github.com/Einlanzerous/construct-server/compare/v4.45.0...v4.46.0) (2026-12-14)


### Features

* **architecture-maps:** ARCH_MAP_SLUG and ARCH_MAP_RESULT, the package skeleton and its test workflow (SERV-356) ([#326](https://github.com/Einlanzerous/construct-server/issues/326)) ([1fefbbf](https://github.com/Einlanzerous/construct-server/commit/1fefbbf3d200573ab6a60dc1fb187b9ee45d88ab))
* **architecture-maps:** the drogue workflow template, estate-results docs and test (SERV-365) ([#331](https://github.com/Einlanzerous/construct-server/issues/331)) ([e74c6df](https://github.com/Einlanzerous/construct-server/commit/e74c6df06cab60aa5c76752867c8ada18a290280))
* **architecture-maps:** the estate sweep behind the private destination lock (SERV-364) ([#330](https://github.com/Einlanzerous/construct-server/issues/330)) ([49937cf](https://github.com/Einlanzerous/construct-server/commit/49937cf3d235beb040062e2f1579bf02c0bfa99a))
* **asr:** add Eidolon's ASR client token to the env manifest (SERV-372) ([#332](https://github.com/Einlanzerous/construct-server/issues/332)) ([5a193fd](https://github.com/Einlanzerous/construct-server/commit/5a193fd2de71181c915018d54fdf9d96ea1d484a))
* **backup:** snapshot the catenary_media volume after the databases (SERV-254) ([#371](https://github.com/Einlanzerous/construct-server/issues/371)) ([7790f1b](https://github.com/Einlanzerous/construct-server/commit/7790f1b0e419e57489c72b77599daf9b76e8e9e0))
* **base-images:** shared publisher with per-name policy and destination lock (SERV-363) ([#328](https://github.com/Einlanzerous/construct-server/issues/328)) ([f669d28](https://github.com/Einlanzerous/construct-server/commit/f669d28ffa23a25a7da903f19a6f2c5deddb4580))
* **catenary:** enable link previews (SERV-379) ([#342](https://github.com/Einlanzerous/construct-server/issues/342)) ([11a79a3](https://github.com/Einlanzerous/construct-server/commit/11a79a3c44cb3076132c0ecb7a9ad12d57bd6638))
* **edge:** route codedrip.zerogravity.industries to the host process behind Access (DRIP-9) ([#355](https://github.com/Einlanzerous/construct-server/issues/355)) ([b816825](https://github.com/Einlanzerous/construct-server/commit/b816825f5798cd6e1712afdc1590566ab9468f07))
* **eidolon:** move speech-to-text to the estate ASR and drop the whisper sidecar (SERV-372) ([#333](https://github.com/Einlanzerous/construct-server/issues/333)) ([8c4de1a](https://github.com/Einlanzerous/construct-server/commit/8c4de1a57a632679e4e29004b9d17fcab7d5206c))
* **satlink:** join open-webui and copyparty to construct_net for reachability checks (SATL-183) ([#372](https://github.com/Einlanzerous/construct-server/issues/372)) ([f321d5a](https://github.com/Einlanzerous/construct-server/commit/f321d5a1fc6cb988769b7230c4552de36a56fbf8))
* **satlink:** wire the Catenary alert bot into satlink (SATL-39) ([#370](https://github.com/Einlanzerous/construct-server/issues/370)) ([9339c75](https://github.com/Einlanzerous/construct-server/commit/9339c75f24fd0d2104042628ad2ecd21a7313f35))
* **sextant:** edge hostname behind owner-only Access (SXT-105) ([#365](https://github.com/Einlanzerous/construct-server/issues/365)) ([bec1690](https://github.com/Einlanzerous/construct-server/commit/bec1690ac2ce880110b83c1a7bf9513dec446d1c))
* **sextant:** MCP listener on construct_net and heitan's sextant backend (SERV-420) ([#364](https://github.com/Einlanzerous/construct-server/issues/364)) ([f945ef9](https://github.com/Einlanzerous/construct-server/commit/f945ef9305319a5f6d322a163c33e596fc2046b2))
* **sextant:** publish port 4015 on the LAN for the digest UI (SERV-408) ([#360](https://github.com/Einlanzerous/construct-server/issues/360)) ([3257fe8](https://github.com/Einlanzerous/construct-server/commit/3257fe89e4d92e166b9d6f4e295762c0cf4f27fc))
* **switchyard:** pass the promote-gate GitHub App variables through compose (SERV-413) ([#362](https://github.com/Einlanzerous/construct-server/issues/362)) ([8c3517a](https://github.com/Einlanzerous/construct-server/commit/8c3517abce85d512fc6dd2f08e864f783c3988fa))


### Bug Fixes

* **arcus:** point the compose healthcheck at /healthz (SATL-125) ([#343](https://github.com/Einlanzerous/construct-server/issues/343)) ([aae00d0](https://github.com/Einlanzerous/construct-server/commit/aae00d01684f378ca3a04a7c6a6d05912cd7822e))
* **argosy-acquisition:** healthchecks for sonarr, radarr, prowlarr, sabnzbd and calibre (SATL-133) ([#354](https://github.com/Einlanzerous/construct-server/issues/354)) ([4916067](https://github.com/Einlanzerous/construct-server/commit/4916067e516c2f1c0e30c178941e2cb03efc748d))
* **argosy-acquisition:** pin bindery by digest to the running image (SERV-425) ([#366](https://github.com/Einlanzerous/construct-server/issues/366)) ([34459d6](https://github.com/Einlanzerous/construct-server/commit/34459d623965c9352b1a43f86dc4b05619ba5192))
* **catenary:** a 2 GiB memory ceiling and GOMEMLIMIT=1600MiB (SERV-375) ([#338](https://github.com/Einlanzerous/construct-server/issues/338)) ([a75bb33](https://github.com/Einlanzerous/construct-server/commit/a75bb3340115988346477787ff7768876ac0b725))
* **compose:** healthchecks for postgres, traefik, crowdsec and ollama (SATL-134) ([#357](https://github.com/Einlanzerous/construct-server/issues/357)) ([e718397](https://github.com/Einlanzerous/construct-server/commit/e71839758c9a09d6b6df356895ef9ad7179dcf75))
* **compose:** healthchecks for wiki, drydock-shell, copyparty and dozzle (SATL-132) ([#353](https://github.com/Einlanzerous/construct-server/issues/353)) ([e42c161](https://github.com/Einlanzerous/construct-server/commit/e42c16103c44e8ee541d2e297b36ffd468b8f44c))
* **compose:** label the /healthz port on interlock-worker, sextant and cook_book (SATL-128) ([#349](https://github.com/Einlanzerous/construct-server/issues/349)) ([d3763e2](https://github.com/Einlanzerous/construct-server/commit/d3763e24f2d8e7ac01e4ad7dec26c5d1dab2240d))
* **compose:** state why catenary-media-init has no healthcheck (SATL-137) ([#352](https://github.com/Einlanzerous/construct-server/issues/352)) ([53454a1](https://github.com/Einlanzerous/construct-server/commit/53454a1b08f4fa8b7a669b8a5903e0a91d17360d))
* **cook_book:** add a compose healthcheck on /healthz (SATL-123) ([#348](https://github.com/Einlanzerous/construct-server/issues/348)) ([ac93d18](https://github.com/Einlanzerous/construct-server/commit/ac93d181c7580f1056624654c6b24b155c063792))
* **deploy:** the sextant env guard accepts SEXTANT_PROFILE_KEY (SXT-97) ([#358](https://github.com/Einlanzerous/construct-server/issues/358)) ([13b9485](https://github.com/Einlanzerous/construct-server/commit/13b948588295eef20ed4dc129e885de8dda48599))
* **deploy:** the sextant env guard drops the retired manager gate key (SERV-374) ([#337](https://github.com/Einlanzerous/construct-server/issues/337)) ([923a79f](https://github.com/Einlanzerous/construct-server/commit/923a79f01f356cc3e81d85b1f44217fb19a77c95))
* **deploy:** the sextant env-file guard follows envFigures, six keys (SERV-368) ([#329](https://github.com/Einlanzerous/construct-server/issues/329)) ([bf67fb3](https://github.com/Einlanzerous/construct-server/commit/bf67fb384fd19973ef2d42b3bf33fc8b6717b094))
* **dev:** healthchecks for lyceum-dev, purser-dev, traefik-dev and cloudflared-dev (SATL-131) ([#351](https://github.com/Einlanzerous/construct-server/issues/351)) ([25d43f9](https://github.com/Einlanzerous/construct-server/commit/25d43f9d7acc0e2a02af473ddde1cc35359d1c8d))
* **edge:** fail check-edge-auth on a router naming no entryPoints (SERV-391) ([#359](https://github.com/Einlanzerous/construct-server/issues/359)) ([55dbab5](https://github.com/Einlanzerous/construct-server/commit/55dbab5fe28364d67f57f0da6723b537c7ee113f))
* **eidolon:** require a bearer on the deployed /ws (EIDO-79) ([#363](https://github.com/Einlanzerous/construct-server/issues/363)) ([f176cc2](https://github.com/Einlanzerous/construct-server/commit/f176cc2be1411ac572e42c378f78efbbff498c5c))
* **eidolon:** set the home time zone for the eidolon service (EIDO-75) ([#335](https://github.com/Einlanzerous/construct-server/issues/335)) ([cdb5674](https://github.com/Einlanzerous/construct-server/commit/cdb5674b4a2e574e718114b39d0f72a1dec8d53a))
* **healthcheck-coverage:** report containers with no health state and no reason (SATL-130) ([#341](https://github.com/Einlanzerous/construct-server/issues/341)) ([8c43083](https://github.com/Einlanzerous/construct-server/commit/8c430837881dc3eb6db0928f9fb69c83ffdc1196))
* **interlock:** point the web healthcheck at /healthz (SATL-124) ([#347](https://github.com/Einlanzerous/construct-server/issues/347)) ([8b2fec4](https://github.com/Einlanzerous/construct-server/commit/8b2fec4235e577406273da241cc4935e40daa104))
* **pr-review:** hosted mode for the shared reviewer, with Access headers and a secret-scope check (SERV-452) ([#369](https://github.com/Einlanzerous/construct-server/issues/369)) ([b2cedcd](https://github.com/Einlanzerous/construct-server/commit/b2cedcd21082f4561ed8e549ea192a68986c5039))
* **semaphore:** remove the unused Semaphore service from the stack (SERV-394) ([#356](https://github.com/Einlanzerous/construct-server/issues/356)) ([ae4ba84](https://github.com/Einlanzerous/construct-server/commit/ae4ba845225e112da698accc1db59fc99c33b254))
* **switchyard:** exclude the docket author's work root from the prompt instruments (SERV-448) ([#367](https://github.com/Einlanzerous/construct-server/issues/367)) ([db2d2b3](https://github.com/Einlanzerous/construct-server/commit/db2d2b3d18a0824835d1c8933a549090c794beb1))

## [4.45.0](https://github.com/Einlanzerous/construct-server/compare/v4.44.0...v4.45.0) (2026-11-26)


### Features

* **base-images:** --json output and a public-only published result (SERV-294) ([#323](https://github.com/Einlanzerous/construct-server/issues/323)) ([53be4a2](https://github.com/Einlanzerous/construct-server/commit/53be4a26c5e01bb7eaa980f84d400605ff3897f0))
* **cook_book:** MCP gateway audience and heitan backend (COOK-52) ([#312](https://github.com/Einlanzerous/construct-server/issues/312)) ([a9b277a](https://github.com/Einlanzerous/construct-server/commit/a9b277aef6f29c24618600e27cc5df7988f47086))
* **deploy:** wire Satlink's Argosy and Lyceum service tokens (SERV-347) ([#317](https://github.com/Einlanzerous/construct-server/issues/317)) ([f6fd026](https://github.com/Einlanzerous/construct-server/commit/f6fd0268924f4cb5e08327e6b442463386f448db))
* **wiki:** answer /healthz in the section 4 JSON shape (SERV-343) ([#318](https://github.com/Einlanzerous/construct-server/issues/318)) ([edaa1c1](https://github.com/Einlanzerous/construct-server/commit/edaa1c19cdc000bb4d574929022e7869d3549f67))


### Bug Fixes

* **base-images:** port the sweep, its wrapper and its publisher to TypeScript (SERV-357) ([#325](https://github.com/Einlanzerous/construct-server/issues/325)) ([db857fe](https://github.com/Einlanzerous/construct-server/commit/db857fe2376ecac0efc91d954d67c5901cef45b4))
* **base-images:** withhold private repo detail from CI logs and the step summary (SERV-350) ([#324](https://github.com/Einlanzerous/construct-server/issues/324)) ([caaa02c](https://github.com/Einlanzerous/construct-server/commit/caaa02c80e6637bad8379e80bf3eb2e46e97cb3b))

## [4.44.0](https://github.com/Einlanzerous/construct-server/compare/v4.43.0...v4.44.0) (2026-11-16)


### Features

* **cf-access-guard:** emit the opaque Access subject as a response header (SATL-24) ([#296](https://github.com/Einlanzerous/construct-server/issues/296)) ([a476e85](https://github.com/Einlanzerous/construct-server/commit/a476e8536c6fb1e0ad6b31f4d7d0debcfb55e795))
* **cfaccess:** opt-in principal mode, vectors spec 2, correct who runs the vectors (SERV-305) ([#294](https://github.com/Einlanzerous/construct-server/issues/294)) ([31790b2](https://github.com/Einlanzerous/construct-server/commit/31790b2bb2b951b3a2e71208a86c338838ac0429))
* **genzo:** compose blocks for trestle-genzo and genzo (GENZO-8) ([#286](https://github.com/Einlanzerous/construct-server/issues/286)) ([54b439f](https://github.com/Einlanzerous/construct-server/commit/54b439f5c05c10860d1b948306605b19eb1bc334))
* **genzo:** the Access application's AUD replaces the placeholder (GENZO-8) ([#293](https://github.com/Einlanzerous/construct-server/issues/293)) ([4978fd4](https://github.com/Einlanzerous/construct-server/commit/4978fd40fbf86a3648a4b43f606aae8af188dcfb))
* **logging:** journald log driver anchor, satlink canary and host drop-ins (SATL-69) ([#297](https://github.com/Einlanzerous/construct-server/issues/297)) ([763fac1](https://github.com/Einlanzerous/construct-server/commit/763fac18f8885fdf9ad61f22b3621da3928b3e67))
* **logging:** wave B, purser and cf-access-guard adopt the journald anchor (SATL-72) ([#304](https://github.com/Einlanzerous/construct-server/issues/304)) ([fd7a54c](https://github.com/Einlanzerous/construct-server/commit/fd7a54c1f4009c9a753715d31da46d4d943eaaa0))
* **logging:** wave C, switchyard adopts the journald anchor (SATL-73) ([#305](https://github.com/Einlanzerous/construct-server/issues/305)) ([c503270](https://github.com/Einlanzerous/construct-server/commit/c5032705694ee37cad4852fb650dd8233740e54a))
* **logging:** wave D, traefik adopts the journald anchor (SATL-74) ([#306](https://github.com/Einlanzerous/construct-server/issues/306)) ([fe9518e](https://github.com/Einlanzerous/construct-server/commit/fe9518e5f957131a7cfc0b1d0e6676aecab4c86a))
* **traefik:** owner-run rollout script for the access-log change (SATL-24) ([#302](https://github.com/Einlanzerous/construct-server/issues/302)) ([0e0fb29](https://github.com/Einlanzerous/construct-server/commit/0e0fb29cd72a7356937f5bed147191e2e9de5ed3))
* **traefik:** rotate the access log and log UA, Upgrade and the Access subject (SATL-24) ([#299](https://github.com/Einlanzerous/construct-server/issues/299)) ([4cfcc94](https://github.com/Einlanzerous/construct-server/commit/4cfcc94577a2870761ac65eb1517b2d179e53b7e))


### Bug Fixes

* **logging:** global journald rate limit, drop inert docker.service drop-in (SATL-83) ([#303](https://github.com/Einlanzerous/construct-server/issues/303)) ([9af59af](https://github.com/Einlanzerous/construct-server/commit/9af59afd34fac2dd549104873222efbe92600ef5))

## [4.43.0](https://github.com/Einlanzerous/construct-server/compare/v4.42.0...v4.43.0) (2026-11-14)


### Features

* **cook_book:** Access env for COOK-23 contributor identity (SERV-262) ([#272](https://github.com/Einlanzerous/construct-server/issues/272)) ([f3c08cb](https://github.com/Einlanzerous/construct-server/commit/f3c08cb8d03033b46e6c516851795e48d3f1210f))
* **edge-auth:** every reader of the MCP gateway's audience agrees, and it is never a web audience (SERV-266) ([#282](https://github.com/Einlanzerous/construct-server/issues/282)) ([e62913f](https://github.com/Einlanzerous/construct-server/commit/e62913f4ff50515c24358f4bc376d8959bef4b06))
* **edge:** check-edge-auth supports mixed hosts (SERV-270, COOK-41) ([#275](https://github.com/Einlanzerous/construct-server/issues/275)) ([56997a8](https://github.com/Einlanzerous/construct-server/commit/56997a8f2f800235894e7c85235b6ab283de911e))
* **edge:** onboard Commonplace at commonplace.zerogravity.industries (SERV-259) ([#271](https://github.com/Einlanzerous/construct-server/issues/271)) ([99918da](https://github.com/Einlanzerous/construct-server/commit/99918da1a9749d415fb5ac299bfe228c2c9e39cd))
* **edge:** split cook_book into cook-login and cook-public (SERV-272, COOK-41) - DO NOT DEPLOY before cook_book 2.2.0 ([#276](https://github.com/Einlanzerous/construct-server/issues/276)) ([9cdffc7](https://github.com/Einlanzerous/construct-server/commit/9cdffc72bedafa7393d311a89456c4919821cfef))
* **mcp:** measure every MCP's tools/list, with a committed baseline and a CI job (SERV-263) ([#273](https://github.com/Einlanzerous/construct-server/issues/273)) ([8896412](https://github.com/Einlanzerous/construct-server/commit/8896412955b6f3f517e9f86f933142b7e510f7e8))
* **satlink:** Access-gated router, pin 0.2.0, Docker-state mount (SATL-58) ([#281](https://github.com/Einlanzerous/construct-server/issues/281)) ([b2f4381](https://github.com/Einlanzerous/construct-server/commit/b2f4381c52642cc0b7e291cfa5ee50dd102fedb7))
* **satlink:** onboard Satlink: compose block, internal backend, env keys, DB (SERV-295) ([#280](https://github.com/Einlanzerous/construct-server/issues/280)) ([b103600](https://github.com/Einlanzerous/construct-server/commit/b103600abcdb13c3d8f4a7e93fce4dbcbb249226))
* SERV-279 — arcus service, tunneled host behind Access, 0.1 pin ([#277](https://github.com/Einlanzerous/construct-server/issues/277)) ([36ccfea](https://github.com/Einlanzerous/construct-server/commit/36ccfeab3175ac2b9282605408fcfc83981700a7))


### Bug Fixes

* SERV-279 — arcus healthcheck probes with bun; the slim image has no wget ([#278](https://github.com/Einlanzerous/construct-server/issues/278)) ([bdef7bc](https://github.com/Einlanzerous/construct-server/commit/bdef7bc3298e0ee5318b1099ed4833061e53ca83))

## [4.42.0](https://github.com/Einlanzerous/construct-server/compare/v4.41.0...v4.42.0) (2026-11-07)


### Features

* **plimsoll:** deploy the service on port 4016 (PLIM-7) ([#266](https://github.com/Einlanzerous/construct-server/issues/266)) ([f3057f3](https://github.com/Einlanzerous/construct-server/commit/f3057f30226fc548e049b07b6c8f55a136366df4))
* **plimsoll:** isolated model sandbox, seed, isolation and canary checks (PLIM-14) ([#269](https://github.com/Einlanzerous/construct-server/issues/269)) ([77cf49e](https://github.com/Einlanzerous/construct-server/commit/77cf49eccde9de6e51d46e18af442ddaac6e592b))
* **plimsoll:** pass age and sex for the cohort comparison (PLIM-13) ([#268](https://github.com/Einlanzerous/construct-server/issues/268)) ([028810e](https://github.com/Einlanzerous/construct-server/commit/028810e4c14c4fc5e68d81064c03889e8730fba5))
* **plimsoll:** pass PLIMSOLL_API_TOKEN to the service (PLIM-12) ([#267](https://github.com/Einlanzerous/construct-server/issues/267)) ([d529223](https://github.com/Einlanzerous/construct-server/commit/d529223a6164e53ea42b05f6123cac62809373d1))
* **postgres:** add a private cluster and back it up (PLIM-8) ([#263](https://github.com/Einlanzerous/construct-server/issues/263)) ([373c345](https://github.com/Einlanzerous/construct-server/commit/373c345117338fcfee335b07400979d25afa6e8a))


### Bug Fixes

* **backup:** name the database on every psql call (PLIM-8) ([#265](https://github.com/Einlanzerous/construct-server/issues/265)) ([6ff3545](https://github.com/Einlanzerous/construct-server/commit/6ff354558f6d9d67c4270d6ad6b2fdf1cd6fa20a))

## [4.41.0](https://github.com/Einlanzerous/construct-server/compare/v4.40.0...v4.41.0) (2026-10-31)


### Features

* **catenary:** media volume, signing-key env and a one-shot owner (SERV-244) ([#260](https://github.com/Einlanzerous/construct-server/issues/260)) ([7e33e89](https://github.com/Einlanzerous/construct-server/commit/7e33e8947b714a343f1a2a0c653fa43e48c97e8e))


### Bug Fixes

* **lyceum:** point invite QRs at the direct host (SERV-255) ([#262](https://github.com/Einlanzerous/construct-server/issues/262)) ([fb28b2c](https://github.com/Einlanzerous/construct-server/commit/fb28b2caf64b5c50452edc18a1e8804245373659))

## [4.40.0](https://github.com/Einlanzerous/construct-server/compare/v4.39.0...v4.40.0) (2026-10-28)


### Features

* **eidolon:** enable the router fast path (EIDO-60) ([#258](https://github.com/Einlanzerous/construct-server/issues/258)) ([6065694](https://github.com/Einlanzerous/construct-server/commit/60656944d7579a1e8aec969c9398837753184e4f))


### Bug Fixes

* **eidolon:** deliver the private ICS feeds from Signet (EIDO-66) ([#259](https://github.com/Einlanzerous/construct-server/issues/259)) ([8e23b3f](https://github.com/Einlanzerous/construct-server/commit/8e23b3f11dd300d759414112f20ec3890d550970))

## [4.39.0](https://github.com/Einlanzerous/construct-server/compare/v4.38.0...v4.39.0) (2026-10-21)


### Features

* **db:** sextant role and databases, backup floor, env key (SERV-242) ([#252](https://github.com/Einlanzerous/construct-server/issues/252)) ([580653a](https://github.com/Einlanzerous/construct-server/commit/580653ab331576d5ee3fef487cb6ab5b617a9a4d))
* **deploy:** sextant is a promotable service (SERV-242) ([#253](https://github.com/Einlanzerous/construct-server/issues/253)) ([f7bf352](https://github.com/Einlanzerous/construct-server/commit/f7bf35249b841078dee787b49a98fb026b9c83fa))
* **stack:** sextant on construct_net — compose block, role, pin, env key, backup floor (SERV-242) ([#250](https://github.com/Einlanzerous/construct-server/issues/250)) ([589f3e1](https://github.com/Einlanzerous/construct-server/commit/589f3e12b669a60596af1453f3fb9aaf24b333d1))


### Bug Fixes

* **switchyard:** exclude the dispatcher's work root from the prompt instruments (SERV-243) ([#249](https://github.com/Einlanzerous/construct-server/issues/249)) ([647c36f](https://github.com/Einlanzerous/construct-server/commit/647c36fa0cc544fa8e8f922eb3d3af11161d79f6))

## [4.38.0](https://github.com/Einlanzerous/construct-server/compare/v4.37.1...v4.38.0) (2026-10-16)


### Features

* **edge:** catenary-direct host on the public entrypoint (CANT-284) ([#244](https://github.com/Einlanzerous/construct-server/issues/244)) ([027add0](https://github.com/Einlanzerous/construct-server/commit/027add0988d326f2ea0fe262f8a545b20448c0c4))
* **eidolon:** onboard eidolon and its whisper sidecar (EIDO-28) ([#245](https://github.com/Einlanzerous/construct-server/issues/245)) ([e03767f](https://github.com/Einlanzerous/construct-server/commit/e03767f1621e6f8d7f279ccd8de8002387629e66))


### Bug Fixes

* **scripts:** feed Switchyard tokens to curl on stdin, not argv (SERV-223) ([#248](https://github.com/Einlanzerous/construct-server/issues/248)) ([720085a](https://github.com/Einlanzerous/construct-server/commit/720085a3dba919e68fcdc082d81d80f6e7c80305))

## [4.37.1](https://github.com/Einlanzerous/construct-server/compare/v4.37.0...v4.37.1) (2026-10-07)


### Bug Fixes

* **backup:** give each destination one nightly deadline so a hang is counted as a miss (SERV-224) ([#242](https://github.com/Einlanzerous/construct-server/issues/242)) ([d6446a5](https://github.com/Einlanzerous/construct-server/commit/d6446a5bd05ca408964942c58266a9abe1351894))

## [4.37.0](https://github.com/Einlanzerous/construct-server/compare/v4.36.0...v4.37.0) (2026-10-04)


### Features

* **chronicle:** mint the Switchyard token as read plus create-only, so triage can file a ticket (SERV-227) ([#237](https://github.com/Einlanzerous/construct-server/issues/237)) ([9554f3d](https://github.com/Einlanzerous/construct-server/commit/9554f3da929614ee3460fdcaecec83343f9891e5))


### Bug Fixes

* **chronicle:** give chronicle the public Switchyard address for ticket links (SERV-230) ([#240](https://github.com/Einlanzerous/construct-server/issues/240)) ([322ebde](https://github.com/Einlanzerous/construct-server/commit/322ebded6e1f98f2af0d92724fd7e42b960ff6b4))

## [4.36.0](https://github.com/Einlanzerous/construct-server/compare/v4.35.0...v4.36.0) (2026-10-04)


### Features

* **chronicle:** switch the Scribe on with two literal env lines (SERV-225) ([#234](https://github.com/Einlanzerous/construct-server/issues/234)) ([1035b19](https://github.com/Einlanzerous/construct-server/commit/1035b1964238cf8ad8d006fc27198d1ecb26d5bf))


### Bug Fixes

* **backup-receiver:** clamp the tunnel MTU so listings fit a 1280 underlay (SERV-226) ([#236](https://github.com/Einlanzerous/construct-server/issues/236)) ([1d0908f](https://github.com/Einlanzerous/construct-server/commit/1d0908f9c6506daf9ae6d8027300e556093772d7))

## [4.35.0](https://github.com/Einlanzerous/construct-server/compare/v4.34.0...v4.35.0) (2026-10-01)


### Features

* **backup:** host wiring for the nightly backup timer (SERV-214) ([#228](https://github.com/Einlanzerous/construct-server/issues/228)) ([eb01351](https://github.com/Einlanzerous/construct-server/commit/eb013514eeae605c09c353e7fb4553fccc40a7fb))
* **backup:** wire the desktop destination, close install.sh's credential argv leaks (SERV-215) ([#230](https://github.com/Einlanzerous/construct-server/issues/230)) ([071d955](https://github.com/Einlanzerous/construct-server/commit/071d955e750858cf32b6dc8ac9a2bccb451e1484))


### Bug Fixes

* **deploy:** run the chronicle tier-1 audit even when edge-auth fails (SERV-220) ([#232](https://github.com/Einlanzerous/construct-server/issues/232)) ([d8320c7](https://github.com/Einlanzerous/construct-server/commit/d8320c7695c7449385d7490552f60c05506be951))
* **edge:** assert an Access application covers each gated host, not just the origin guard (SERV-171) ([#231](https://github.com/Einlanzerous/construct-server/issues/231)) ([862d94b](https://github.com/Einlanzerous/construct-server/commit/862d94bf1706df1c1295d921466ce3c61ddd92f9))

## [4.34.0](https://github.com/Einlanzerous/construct-server/compare/v4.33.0...v4.34.0) (2026-09-27)


### Features

* **backup:** nightly Postgres backup producer (SERV-213) ([#226](https://github.com/Einlanzerous/construct-server/issues/226)) ([486d235](https://github.com/Einlanzerous/construct-server/commit/486d2352b0c201a90f1301b338e507821f332896))
* **trestle:** onboard Trestle — public media router, third edge-auth exemption, tag pin (SERV-206) ([#222](https://github.com/Einlanzerous/construct-server/issues/222)) ([ff2dde1](https://github.com/Einlanzerous/construct-server/commit/ff2dde1f2f091251d176e89843c017682f21f523))


### Bug Fixes

* **ansible:** retire the github_runner role that would replace a live runner (SERV-181) ([#227](https://github.com/Einlanzerous/construct-server/issues/227)) ([3636d65](https://github.com/Einlanzerous/construct-server/commit/3636d6581208bf8ab0d5c4bc9f9510ed1dea86a0))
* **pr-review:** list changed files via the files API so triage survives a 20,000-line diff (SERV-198) ([#225](https://github.com/Einlanzerous/construct-server/issues/225)) ([e6ad725](https://github.com/Einlanzerous/construct-server/commit/e6ad72598ae41eb0a0e48c9b262dd13bde1758a2))

## [4.33.0](https://github.com/Einlanzerous/construct-server/compare/v4.32.1...v4.33.0) (2026-09-23)


### Features

* **backup:** a copyable receiver bundle that proves its own guarantees (SERV-167) ([#220](https://github.com/Einlanzerous/construct-server/issues/220)) ([2042573](https://github.com/Einlanzerous/construct-server/commit/2042573cb1f8665a3e9b3892e5b442ab44a6e310))
* **catenary:** expose the provisioning port and wire purser's connector (SERV-202) ([#221](https://github.com/Einlanzerous/construct-server/issues/221)) ([bf894a1](https://github.com/Einlanzerous/construct-server/commit/bf894a1bc14b50ef1187845c523201d21c8fda1e))
* **comfyui:** FLUX.1 Kontext poster workflow, and survive the host OOM it exposed (IDEA-52) ([#210](https://github.com/Einlanzerous/construct-server/issues/210)) ([cf8135f](https://github.com/Einlanzerous/construct-server/commit/cf8135fe87f27dc8740769b17992bdabdada7d65))
* **comfyui:** run ComfyUI on the R9700 as its own compose project (IDEA-52) ([#207](https://github.com/Einlanzerous/construct-server/issues/207)) ([9660edb](https://github.com/Einlanzerous/construct-server/commit/9660edb3da5f21733c876cd19730bac6d65f30d2))
* **comfyui:** Track B — SDXL + ControlNet + IP-Adapter, with the weights Track A lacked (IDEA-52) ([#212](https://github.com/Einlanzerous/construct-server/issues/212)) ([6309fdc](https://github.com/Einlanzerous/construct-server/commit/6309fdc99b9b823c41548e06d9d534a3211b0ab9))
* **comfyui:** turn on the asset browser (IDEA-52) ([#214](https://github.com/Einlanzerous/construct-server/issues/214)) ([e8bbab5](https://github.com/Einlanzerous/construct-server/commit/e8bbab5e8edad34ff9af00ab30750ca3a44caa5d))
* **poster:** polaroid layout — derived bottom band, one-line title (IDEA-52) ([#219](https://github.com/Einlanzerous/construct-server/issues/219)) ([2103504](https://github.com/Einlanzerous/construct-server/commit/2103504b3b55a6972237b44d6824150982a8074d))
* **poster:** SVG magnet template — frame, title band, embedded type (IDEA-52) ([#215](https://github.com/Einlanzerous/construct-server/issues/215)) ([6c2893b](https://github.com/Einlanzerous/construct-server/commit/6c2893bcfbe1a4779543f9d575d24c09c0368883))
* **repaint:** deterministic colour correction for the poster art (IDEA-52) ([#218](https://github.com/Einlanzerous/construct-server/issues/218)) ([2dcd290](https://github.com/Einlanzerous/construct-server/commit/2dcd290629734c7be8b8ed842ee50f68656a3000))


### Bug Fixes

* **comfyui:** record that Kontext reproduces a style reference rather than applying it (IDEA-52) ([#211](https://github.com/Einlanzerous/construct-server/issues/211)) ([ae8989e](https://github.com/Einlanzerous/construct-server/commit/ae8989e3c038c982a41ba0ef63067dd4502ffede))
* **comfyui:** stop the prompt prescribing a palette, add --accent for subject colour (IDEA-52) ([#213](https://github.com/Einlanzerous/construct-server/issues/213)) ([35e88a8](https://github.com/Einlanzerous/construct-server/commit/35e88a899cd7c6431e83aa2ab131906755226c03))
* **comfyui:** stop the style reference dragging its jungle into alpine scenes (IDEA-52) ([#217](https://github.com/Einlanzerous/construct-server/issues/217)) ([8fb8841](https://github.com/Einlanzerous/construct-server/commit/8fb8841113acb3937ff359ed327128acd41c2b6e))

## [4.32.1](https://github.com/Einlanzerous/construct-server/compare/v4.32.0...v4.32.1) (2026-09-17)


### Bug Fixes

* **deploy:** fail the deploy on a rendered .env missing a required key (SERV-173) ([#206](https://github.com/Einlanzerous/construct-server/issues/206)) ([8c2ec75](https://github.com/Einlanzerous/construct-server/commit/8c2ec75e4b1a24538700467e655060318367af3c))
* **promote:** teach promote.yml that catenary exists (SERV-191) ([#203](https://github.com/Einlanzerous/construct-server/issues/203)) ([49c69d7](https://github.com/Einlanzerous/construct-server/commit/49c69d7d97705b082a932a38fa40318631be463c))
* **wiki:** derive nav labels from the compose banners instead of printing them (SERV-186) ([#205](https://github.com/Einlanzerous/construct-server/issues/205)) ([7933e60](https://github.com/Einlanzerous/construct-server/commit/7933e60d9a4f33aad41bdeb60b3704200b825fae))

## [4.32.0](https://github.com/Einlanzerous/construct-server/compare/v4.31.0...v4.32.0) (2026-09-14)


### Features

* **promote:** title each run by its inputs — kind, service, version, who asked (SERV-188) ([#201](https://github.com/Einlanzerous/construct-server/issues/201)) ([a6bef44](https://github.com/Einlanzerous/construct-server/commit/a6bef449038da7290f02ce740300d55fa6e13261))
* **wiki:** publish the generated corpus to the deploy root and mount it read-only into chronicle (SERV-189) ([#199](https://github.com/Einlanzerous/construct-server/issues/199)) ([d2bab34](https://github.com/Einlanzerous/construct-server/commit/d2bab341cfca6fafce216afd7d1e714d4db30ad0))


### Bug Fixes

* **pr-review:** run the host's Claude Code instead of installing one per run (SERV-114) ([#202](https://github.com/Einlanzerous/construct-server/issues/202)) ([52338f9](https://github.com/Einlanzerous/construct-server/commit/52338f9360924043e4dcc831fe41b0190ef848e1))

## [4.31.0](https://github.com/Einlanzerous/construct-server/compare/v4.30.0...v4.31.0) (2026-09-14)


### Features

* **chronicle:** hand it Switchyard and Amber, read-only (SERV-185) ([#197](https://github.com/Einlanzerous/construct-server/issues/197)) ([e5b7717](https://github.com/Einlanzerous/construct-server/commit/e5b7717c23f7c8eb1fcaf1e45baab9d124bee14a))
* **db:** provision chronicle and asr in init-db.sh, PUBLIC revoked (SERV-169) ([#189](https://github.com/Einlanzerous/construct-server/issues/189)) ([79dd6a7](https://github.com/Einlanzerous/construct-server/commit/79dd6a7094a2479bb564066e3401629aabb8e098))
* **db:** provision chronicle_tier1 in init-db.sh and hand chronicle its tier-1 DSN (SERV-182) ([#195](https://github.com/Einlanzerous/construct-server/issues/195)) ([3421871](https://github.com/Einlanzerous/construct-server/commit/3421871c0bad96efb12069ad363d54b53f9400a9))
* **deploy:** gate every deploy on chronicle tier1-audit (SERV-183) ([#196](https://github.com/Einlanzerous/construct-server/issues/196)) ([bae52ec](https://github.com/Einlanzerous/construct-server/commit/bae52ec930b3c39060f56f588a2caa769630026a))
* **deploy:** guard every first-party base image against EOL and floating tags (SERV-170) ([#194](https://github.com/Einlanzerous/construct-server/issues/194)) ([871dbf0](https://github.com/Einlanzerous/construct-server/commit/871dbf02d6c2c3106a812645eaf8b0478a228bba))
* **deploy:** pass GITHUB_DISPATCH_TOKEN through to switchyard (SERV-178) ([96e8481](https://github.com/Einlanzerous/construct-server/commit/96e8481149e445a5b35bd915b932b87f18ee7994))


### Bug Fixes

* **crowdsec:** stop Argosy HLS segment fetches from banning viewers (SERV-184) ([#198](https://github.com/Einlanzerous/construct-server/issues/198)) ([a46384f](https://github.com/Einlanzerous/construct-server/commit/a46384f95ece831a611ec6c08598269a8fb87b1a))
* **db:** db-init reads the host init-db.sh, not the container's stale copy (SERV-172) ([#192](https://github.com/Einlanzerous/construct-server/issues/192)) ([0853130](https://github.com/Einlanzerous/construct-server/commit/0853130e869a805cebface47c054218ea0eea17a))
* **runner:** pin every self-hosted runner's node to fnm's default alias (SERV-135) ([#193](https://github.com/Einlanzerous/construct-server/issues/193)) ([9ee12d1](https://github.com/Einlanzerous/construct-server/commit/9ee12d1921ca954c21163fa6cccecb6b4a713449))

## [4.30.0](https://github.com/Einlanzerous/construct-server/compare/v4.29.0...v4.30.0) (2026-09-04)


### Features

* **edge:** audiences must be distinct, and match the map entry for their own host (SERV-162) ([#186](https://github.com/Einlanzerous/construct-server/issues/186)) ([0bd4fb5](https://github.com/Einlanzerous/construct-server/commit/0bd4fb5001b508467163a50b05d4bb81ccdebc0c))
* **wiki:** render each repo's archify system map from a committed IR (SERV-159) ([#188](https://github.com/Einlanzerous/construct-server/issues/188)) ([51695a0](https://github.com/Einlanzerous/construct-server/commit/51695a02ba288b106204a33a563bcda42a0f99a2))

## [4.29.0](https://github.com/Einlanzerous/construct-server/compare/v4.28.0...v4.29.0) (2026-09-03)


### Features

* **edge:** cross-check the MCP Access audience pair (SERV-161) ([#185](https://github.com/Einlanzerous/construct-server/issues/185)) ([901fb56](https://github.com/Einlanzerous/construct-server/commit/901fb566b1d7215941a006ae776e5fcdc3325fc7))
* **edge:** switchyard-mcp container and internal-only router for mcp.zerogravity.industries (SERV-99) ([#182](https://github.com/Einlanzerous/construct-server/issues/182)) ([0e40f2a](https://github.com/Einlanzerous/construct-server/commit/0e40f2a80e196eb03aeeabb10708adf552af657e))


### Bug Fixes

* **switchyard:** accept the MCP application's Access audience in the SSO exchange (SERV-99) ([#184](https://github.com/Einlanzerous/construct-server/issues/184)) ([506ff2a](https://github.com/Einlanzerous/construct-server/commit/506ff2a8378ee84300aa74ba700e3c73a01fc72c))
* **switchyard:** pass AMBER_EXCLUDE_PROJECT_PREFIXES, or the docket's first reading is 4.5x wrong (SWY-334) ([#180](https://github.com/Einlanzerous/construct-server/issues/180)) ([ba5fa55](https://github.com/Einlanzerous/construct-server/commit/ba5fa55119ffac92dc99e9f3523b7f419810f19a))

## [4.28.0](https://github.com/Einlanzerous/construct-server/compare/v4.27.0...v4.28.0) (2026-09-01)


### Features

* **promote:** authenticated dispatch path so Switchyard can trigger promote.yml (SERV-104) ([#178](https://github.com/Einlanzerous/construct-server/issues/178)) ([49833f5](https://github.com/Einlanzerous/construct-server/commit/49833f5e42f4acaae9f24088fa84f0cfadbfc040))

## [4.27.0](https://github.com/Einlanzerous/construct-server/compare/v4.26.1...v4.27.0) (2026-08-30)


### Features

* **asr:** deploy the shared transcription service and turn Chronicle's pump on (SERV-156) ([#177](https://github.com/Einlanzerous/construct-server/issues/177)) ([08bc046](https://github.com/Einlanzerous/construct-server/commit/08bc0465728d07e162e89360e72616e731e3c751))
* **verify:** post-deploy verifier as a Claude Code runner job (SERV-80) ([#175](https://github.com/Einlanzerous/construct-server/issues/175)) ([aa5e86d](https://github.com/Einlanzerous/construct-server/commit/aa5e86d8a296db6a614e52bc963b7f5ead325701))

## [4.26.1](https://github.com/Einlanzerous/construct-server/compare/v4.26.0...v4.26.1) (2026-08-28)


### Bug Fixes

* **ansible:** gate the bootstrap .env check on the copy it guards (SERV-153) ([#170](https://github.com/Einlanzerous/construct-server/issues/170)) ([55cb301](https://github.com/Einlanzerous/construct-server/commit/55cb301810096fa5f1ee5dba4ff5613e28c5f90d))
* **ansible:** gate the bootstrap .env copy too, and reject empty values (SERV-153) ([#172](https://github.com/Einlanzerous/construct-server/issues/172)) ([eee3bcc](https://github.com/Einlanzerous/construct-server/commit/eee3bcc40e384790528d928c95ced60845e0bc23))

## [4.26.0](https://github.com/Einlanzerous/construct-server/compare/v4.25.0...v4.26.0) (2026-08-28)


### Features

* **chronicle:** give Chronicle its capture config (SERV-151) ([#168](https://github.com/Einlanzerous/construct-server/issues/168)) ([fd5970f](https://github.com/Einlanzerous/construct-server/commit/fd5970fd397afeeeb7070fd86101665f3e1a88d6))

## [4.25.0](https://github.com/Einlanzerous/construct-server/compare/v4.24.0...v4.25.0) (2026-08-27)


### Features

* **cfaccess:** one Cloudflare Access verifier for the estate (SERV-131) ([#154](https://github.com/Einlanzerous/construct-server/issues/154)) ([c65266d](https://github.com/Einlanzerous/construct-server/commit/c65266d17b9ce7c4f0baef40b0d16b09b943561d))
* **chronicle:** serve Chronicle on both entrypoints (CHRN-16, SERV-139) ([#162](https://github.com/Einlanzerous/construct-server/issues/162)) ([d552bd5](https://github.com/Einlanzerous/construct-server/commit/d552bd51b980aa0e57113b26b67125c7d5d011a1))
* **chronicle:** stamp X-Chronicle-Proxy-Secret at the edge (SERV-148) ([#166](https://github.com/Einlanzerous/construct-server/issues/166)) ([1202fd0](https://github.com/Einlanzerous/construct-server/commit/1202fd0b8916edfdc1316474c6a5d684cedea370))
* **delivery:** probe the whole dev tier, not just switchyard (SERV-140) ([#163](https://github.com/Einlanzerous/construct-server/issues/163)) ([7d5d33a](https://github.com/Einlanzerous/construct-server/commit/7d5d33af3cd8d4fc3300c190f45aaefd1a55ccd4))
* **pr-review:** export the PR ref, the round and the pass (SERV-127) ([#152](https://github.com/Einlanzerous/construct-server/issues/152)) ([07857e9](https://github.com/Einlanzerous/construct-server/commit/07857e99dde7b8628e9cf230d293ba1f6b3aeffb))
* **purser:** pass the CF spin-up ids through to the container (PRSR-11) ([#148](https://github.com/Einlanzerous/construct-server/issues/148)) ([b86e5fd](https://github.com/Einlanzerous/construct-server/commit/b86e5fd59602e5664b087b191da8343fd501609c))


### Bug Fixes

* **pr-review:** count the files a release TYPE writes as release material (SERV-142) ([#161](https://github.com/Einlanzerous/construct-server/issues/161)) ([97f97fd](https://github.com/Einlanzerous/construct-server/commit/97f97fde074f02793aadf9b656b9f746da691375))
* **pr-review:** drop the temporary prompt_ref pin merged in [#164](https://github.com/Einlanzerous/construct-server/issues/164) (SERV-143) ([#165](https://github.com/Einlanzerous/construct-server/issues/165)) ([70f6898](https://github.com/Einlanzerous/construct-server/commit/70f68982440ee37894c02b9f02268d4305323358))
* **pr-review:** stage scratch off the shared /tmp, and gate on the body being this run's (SERV-143, SERV-137, SERV-138) ([#164](https://github.com/Einlanzerous/construct-server/issues/164)) ([af8b1cc](https://github.com/Einlanzerous/construct-server/commit/af8b1cc78241f9a8fc1220b015ad3f8c2d7ca7e7))
* **promote:** teach promote.yml that chronicle exists (SERV-149) ([#167](https://github.com/Einlanzerous/construct-server/issues/167)) ([31b13fb](https://github.com/Einlanzerous/construct-server/commit/31b13fb338e653bb5345500ca34727c062880560))

## [4.24.0](https://github.com/Einlanzerous/construct-server/compare/v4.23.0...v4.24.0) (2026-08-23)


### Features

* **delivery:** write the day-one version rule and let the reconciler see signet (SERV-128) ([#145](https://github.com/Einlanzerous/construct-server/issues/145)) ([1e88a68](https://github.com/Einlanzerous/construct-server/commit/1e88a680280f0379792d86c26e9f564f3aba73c0))

## [4.23.0](https://github.com/Einlanzerous/construct-server/compare/v4.22.0...v4.23.0) (2026-08-22)


### Features

* **deploy:** gate the prod deploy on switchyard token shape too (SERV-124) ([#140](https://github.com/Einlanzerous/construct-server/issues/140)) ([a8d5949](https://github.com/Einlanzerous/construct-server/commit/a8d5949b46b108f737065e0938085da4f778aa16))


### Bug Fixes

* **ci:** review a PR that has never been reviewed, whatever the action (SERV-126) ([#141](https://github.com/Einlanzerous/construct-server/issues/141)) ([9612f22](https://github.com/Einlanzerous/construct-server/commit/9612f222f1d1932479ed8bc386499c62ab1d54c5))

## [4.22.0](https://github.com/Einlanzerous/construct-server/compare/v4.21.0...v4.22.0) (2026-08-22)


### Features

* **dev:** give dev its own edge rather than a leg of prod's Traefik (SERV-93) ([#137](https://github.com/Einlanzerous/construct-server/issues/137)) ([4a0cc6f](https://github.com/Einlanzerous/construct-server/commit/4a0cc6f0c471063f09e1d4ca6940874ca018a2bf))


### Bug Fixes

* **dev:** create the dev root's nested dirs before rsyncing into them (SERV-93) ([#139](https://github.com/Einlanzerous/construct-server/issues/139)) ([73225ad](https://github.com/Einlanzerous/construct-server/commit/73225ada3b6e65990f56ee8519171348b2472438))

## [4.21.0](https://github.com/Einlanzerous/construct-server/compare/v4.20.0...v4.21.0) (2026-08-21)


### Features

* **dev:** fail the deploy when dev renders a token switchyard will refuse (SERV-118) ([#135](https://github.com/Einlanzerous/construct-server/issues/135)) ([4f2f7c4](https://github.com/Einlanzerous/construct-server/commit/4f2f7c493ea379db742b2189ae109ccd0cdf48cc))


### Bug Fixes

* **delivery:** guard the image lookups so one pruned image cannot kill the report (SERV-123) ([#134](https://github.com/Einlanzerous/construct-server/issues/134)) ([1c38515](https://github.com/Einlanzerous/construct-server/commit/1c38515309628b558f11d346ef976f1d805b17f8))

## [4.20.0](https://github.com/Einlanzerous/construct-server/compare/v4.19.1...v4.20.0) (2026-08-21)


### Features

* **delivery:** report every deploy to the Switchyard ledger (SERV-117) ([#130](https://github.com/Einlanzerous/construct-server/issues/130)) ([c388491](https://github.com/Einlanzerous/construct-server/commit/c388491b49e28c9f2182606d409b6146dcfc3474))


### Bug Fixes

* **delivery:** the hourly cron no longer steals a release's enrichment (SERV-121) ([#133](https://github.com/Einlanzerous/construct-server/issues/133)) ([d450848](https://github.com/Einlanzerous/construct-server/commit/d450848e386cb0923b7dcc0056722c5d8d92f764))
* **delivery:** vendor the reporter — a public repo cannot resolve a private action (SERV-119) ([#132](https://github.com/Einlanzerous/construct-server/issues/132)) ([a5891f9](https://github.com/Einlanzerous/construct-server/commit/a5891f99e6e44fef1d95de818b32b6dd06bcbe27))

## [4.19.1](https://github.com/Einlanzerous/construct-server/compare/v4.19.0...v4.19.1) (2026-08-20)


### Bug Fixes

* **ci:** derive the release file set from release-please-config (SERV-92) ([52b862d](https://github.com/Einlanzerous/construct-server/commit/52b862ddb5068010d9f0affa53188cc228d6c959))
* **purser:** present purser's own Switchyard token, not the revoked bootstrap (SERV-113) ([#127](https://github.com/Einlanzerous/construct-server/issues/127)) ([802141f](https://github.com/Einlanzerous/construct-server/commit/802141fe2bd1a2888b3aab04fabeb94170574e69))
* **switchyard:** pass Amber's base URL and token through to the container (SERV-116) ([#129](https://github.com/Einlanzerous/construct-server/issues/129)) ([b3a28de](https://github.com/Einlanzerous/construct-server/commit/b3a28de2b5af42f6be2441c6d1dba12642fdd30e))

## [4.19.0](https://github.com/Einlanzerous/construct-server/compare/v4.18.0...v4.19.0) (2026-08-19)


### Features

* **ci:** extract the PR reviewer into a reusable workflow (SERV-92) ([c766960](https://github.com/Einlanzerous/construct-server/commit/c7669604b546a2db5e52b653987f573abf9c4c15))
* **delivery:** schedule the dev-tier delivery prober on a systemd timer (SERV-111) ([#123](https://github.com/Einlanzerous/construct-server/issues/123)) ([6392293](https://github.com/Einlanzerous/construct-server/commit/639229303d27a7d0b3d2516ecf96cb333eb39b67))
* **deploy:** deploy dev on a schedule and pin the third-party images (SERV-97, SERV-105) ([#116](https://github.com/Einlanzerous/construct-server/issues/116)) ([c0aeaab](https://github.com/Einlanzerous/construct-server/commit/c0aeaabdb44723cefa44382efd06ad1c69c44d71))
* **edge:** validate the Cloudflare Access JWT at the origin (SERV-106) ([#119](https://github.com/Einlanzerous/construct-server/issues/119)) ([e064ade](https://github.com/Einlanzerous/construct-server/commit/e064ade6af9ef3d198270dfcf432f0d6bbfc273b))


### Bug Fixes

* **ci:** the prompt source cannot derive from job_workflow_ref (SERV-92) ([#122](https://github.com/Einlanzerous/construct-server/issues/122)) ([d4d835f](https://github.com/Einlanzerous/construct-server/commit/d4d835f5d9b50e95195d769b0e539ade93ea7db8))
* **deploy:** scope a promote's pull to the pins it moved (SERV-109) ([#120](https://github.com/Einlanzerous/construct-server/issues/120)) ([9b2fe27](https://github.com/Einlanzerous/construct-server/commit/9b2fe27c425faf5e2965033ef4b91d0f6ef78611))

## [4.18.0](https://github.com/Einlanzerous/construct-server/compare/v4.17.1...v4.18.0) (2026-08-17)


### Features

* **deploy:** add promote/rollback as one gated workflow (SERV-78, SERV-79) ([#114](https://github.com/Einlanzerous/construct-server/issues/114)) ([48c87b4](https://github.com/Einlanzerous/construct-server/commit/48c87b44cd85a2fded04f975af1e92a06ecd39c7))


### Bug Fixes

* **compose:** pin postgres and make the health signal reach something (SERV-102) ([#113](https://github.com/Einlanzerous/construct-server/issues/113)) ([f3438de](https://github.com/Einlanzerous/construct-server/commit/f3438def5017816ad3a1eb6373c6c12a926ba422))
* **deploy:** move amber onto 0.7 — the pin sat two releases behind (AMBR-7) ([#111](https://github.com/Einlanzerous/construct-server/issues/111)) ([cb28f2b](https://github.com/Einlanzerous/construct-server/commit/cb28f2b1a630000cbe7ba33142bccead2d4f3d0c))
* **edge:** bind the internal entrypoint to one address, not every interface (SERV-107) ([#115](https://github.com/Einlanzerous/construct-server/issues/115)) ([99f01b9](https://github.com/Einlanzerous/construct-server/commit/99f01b962f7c1dc6be512ffa00a4f2e42e0bd839))

## [4.17.1](https://github.com/Einlanzerous/construct-server/compare/v4.17.0...v4.17.1) (2026-08-15)


### Bug Fixes

* **wiki:** authenticate the doc fetch and stop on rate limit (SERV-101) ([#109](https://github.com/Einlanzerous/construct-server/issues/109)) ([65f6f87](https://github.com/Einlanzerous/construct-server/commit/65f6f879fc4c16f0c412f313128e3ce17847ebfc))

## [4.17.0](https://github.com/Einlanzerous/construct-server/compare/v4.16.1...v4.17.0) (2026-08-15)


### Features

* **dev:** second compose project with its own network and Postgres (SERV-77) ([#106](https://github.com/Einlanzerous/construct-server/issues/106)) ([2d02712](https://github.com/Einlanzerous/construct-server/commit/2d027122d5e635cc854377585a3b6de9ad09068f))
* **wiki:** tier-1 estate wiki, generated from the stack definition (SERV-101, SERV-96) ([#108](https://github.com/Einlanzerous/construct-server/issues/108)) ([9b413d8](https://github.com/Einlanzerous/construct-server/commit/9b413d8cd26e5f8debc982f9b6a0f7d806d08b0f))


### Bug Fixes

* **bakeoff:** muse-glimmer:30b evaluation + grade any results dir (SERV-95) ([#107](https://github.com/Einlanzerous/construct-server/issues/107)) ([c0db968](https://github.com/Einlanzerous/construct-server/commit/c0db96899fb6672540b4ce5d52af34c8aa88eab6))
* **deploy:** pin real first-party tag values and fail loudly if they vanish (SERV-88) ([#103](https://github.com/Einlanzerous/construct-server/issues/103)) ([dab5e05](https://github.com/Einlanzerous/construct-server/commit/dab5e05b3702e7b57e55d0abc73ccea3a5cfc08b))
* **deploy:** reconcile amber and purser onto release tags (SERV-89) ([#105](https://github.com/Einlanzerous/construct-server/issues/105)) ([34b1f15](https://github.com/Einlanzerous/construct-server/commit/34b1f1555a629d5540bd6aae58e7316ec704dd0d))

## [4.16.1](https://github.com/Einlanzerous/construct-server/compare/v4.16.0...v4.16.1) (2026-08-09)


### Bug Fixes

* **ansible:** stop bouncing the Docker daemon on every .env change (SERV-84) ([#98](https://github.com/Einlanzerous/construct-server/issues/98)) ([4b8542f](https://github.com/Einlanzerous/construct-server/commit/4b8542fd1b8397c149061c778242c3b08fc762cf))
* **compose:** scope single-service recreates with --no-deps (SERV-63) ([#100](https://github.com/Einlanzerous/construct-server/issues/100)) ([b119e92](https://github.com/Einlanzerous/construct-server/commit/b119e9247b114c68cb79de1238e6e05ff8f1044d))
* **compose:** scope watchtower to opt-in and pin first-party tags (SERV-75, SERV-74) ([#102](https://github.com/Einlanzerous/construct-server/issues/102)) ([ca80feb](https://github.com/Einlanzerous/construct-server/commit/ca80feb9ed72db892c44c14a0bf55d2dafc5fd15))
* **deploy:** deploy from /opt/construct-server, not two checkouts (SERV-76) ([#101](https://github.com/Einlanzerous/construct-server/issues/101)) ([04e5122](https://github.com/Einlanzerous/construct-server/commit/04e5122730f5d9c9ef5e58d347198fda0f1dbb02))
* **signet:** bind the docker bridge and restart on clean exit (SERV-69, SERV-70) ([#99](https://github.com/Einlanzerous/construct-server/issues/99)) ([3d8c694](https://github.com/Einlanzerous/construct-server/commit/3d8c694f99ff05ad9f62a240be8ff9e6b644ea82))
* **switchyard:** give the external-ref poller its own scoped PAT (SERV-4) ([#94](https://github.com/Einlanzerous/construct-server/issues/94)) ([87d71d0](https://github.com/Einlanzerous/construct-server/commit/87d71d08be132837d51d093b591008ef3badadbb))

## [4.16.0](https://github.com/Einlanzerous/construct-server/compare/v4.15.0...v4.16.0) (2026-08-06)


### Features

* **drydock:** add the drydock-shell container (SERV-71) ([#92](https://github.com/Einlanzerous/construct-server/issues/92)) ([f32bd3b](https://github.com/Einlanzerous/construct-server/commit/f32bd3bdd2600aa031aafe2596264a1bbde3dc21))

## [4.15.0](https://github.com/Einlanzerous/construct-server/compare/v4.14.0...v4.15.0) (2026-08-04)


### Features

* **amber:** drop the AMBER_CLEANUP_PERIOD_DAYS override (AMBR-5) ([#90](https://github.com/Einlanzerous/construct-server/issues/90)) ([ac126e6](https://github.com/Einlanzerous/construct-server/commit/ac126e652459692f093f8ed70b381c71cdc04030))
* **ci:** fresh-context PR reviewer with risk-based triggering (SERV-59) ([#87](https://github.com/Einlanzerous/construct-server/issues/87)) ([a39e842](https://github.com/Einlanzerous/construct-server/commit/a39e842306532da9872b740b73421431a4e5ef6e))


### Bug Fixes

* **ci:** reviewer reads the PR's CLAUDE.md as a proposal (SERV-67) ([#91](https://github.com/Einlanzerous/construct-server/issues/91)) ([016e847](https://github.com/Einlanzerous/construct-server/commit/016e84768cf2f0c1f0fccb5886400a91eceebcd6))

## [4.14.0](https://github.com/Einlanzerous/construct-server/compare/v4.13.0...v4.14.0) (2026-07-31)


### Features

* **signet:** auto-deploy the daemon on release with an approval gate (SERV-62) ([#82](https://github.com/Einlanzerous/construct-server/issues/82)) ([0498342](https://github.com/Einlanzerous/construct-server/commit/0498342f585056bcf2af4213bac39d13380eeb2a))


### Bug Fixes

* **signet:** put user-installed ansible on the runner's PATH (SERV-62) ([#85](https://github.com/Einlanzerous/construct-server/issues/85)) ([a83f022](https://github.com/Einlanzerous/construct-server/commit/a83f022f794aa4d7594b97083f5939d5bdefedc3))
* **signet:** render the sudoers rule via template, not copy content (SERV-62) ([#84](https://github.com/Einlanzerous/construct-server/issues/84)) ([4c7b3cc](https://github.com/Einlanzerous/construct-server/commit/4c7b3cc2a6d1f8973242abc1fac95ce297fa5b5d))
* **signet:** resolve the signet role from ansible/ops playbooks (SERV-62) ([#86](https://github.com/Einlanzerous/construct-server/issues/86)) ([fe9cb0e](https://github.com/Einlanzerous/construct-server/commit/fe9cb0e17003e282c94edb7e617d24619429fe1e))

## [4.13.0](https://github.com/Einlanzerous/construct-server/compare/v4.12.1...v4.13.0) (2026-07-27)


### Features

* **edge:** add Lyceum direct public 443 route (SERV-60) ([#80](https://github.com/Einlanzerous/construct-server/issues/80)) ([6c6e359](https://github.com/Einlanzerous/construct-server/commit/6c6e35901c1be15f262843d4a7af00bd48442ecf))

## [4.12.1](https://github.com/Einlanzerous/construct-server/compare/v4.12.0...v4.12.1) (2026-07-24)


### Bug Fixes

* **git:** normalize all text files to LF via .gitattributes (SERV-52) ([#78](https://github.com/Einlanzerous/construct-server/issues/78)) ([8197e03](https://github.com/Einlanzerous/construct-server/commit/8197e03e0d9b30b64016f416dbd68cc2ed69e123))

## [4.12.0](https://github.com/Einlanzerous/construct-server/compare/v4.11.1...v4.12.0) (2026-07-24)


### Features

* **purser:** wire the Argosy connector env (SERV-50) ([#75](https://github.com/Einlanzerous/construct-server/issues/75)) ([de5c8d1](https://github.com/Einlanzerous/construct-server/commit/de5c8d14f34b843a183b432ea13d4f0ce4cc128f))

## [4.11.1](https://github.com/Einlanzerous/construct-server/compare/v4.11.0...v4.11.1) (2026-07-24)


### Bug Fixes

* **switchyard:** don't set an empty SIGNET_API_TOKEN (crash-loop) ([#74](https://github.com/Einlanzerous/construct-server/issues/74)) ([1fdb8e5](https://github.com/Einlanzerous/construct-server/commit/1fdb8e51f64fc80d312d2571f16616cf7d30490a))

## [4.11.0](https://github.com/Einlanzerous/construct-server/compare/v4.10.0...v4.11.0) (2026-07-24)


### Features

* **signet:** deploy host daemon — systemd unit + Switchyard wiring (SERV-44) ([#72](https://github.com/Einlanzerous/construct-server/issues/72)) ([b72fa08](https://github.com/Einlanzerous/construct-server/commit/b72fa080d2d547f56c81e13c2bfb097c7845dcfc))

## [4.10.0](https://github.com/Einlanzerous/construct-server/compare/v4.9.0...v4.10.0) (2026-07-23)


### Features

* **edge:** Argosy WAN path live + CrowdSec hardening (SERV-26, SERV-27) ([#70](https://github.com/Einlanzerous/construct-server/issues/70)) ([743a40d](https://github.com/Einlanzerous/construct-server/commit/743a40d36ae3c403fab3d7a435364762e0301c20))

## [4.9.0](https://github.com/Einlanzerous/construct-server/compare/v4.8.0...v4.9.0) (2026-07-20)


### Features

* **lyceum:** tunnel + Cloudflare Access edge for lyceum.zerogravity.industries (LYCM-803) ([#68](https://github.com/Einlanzerous/construct-server/issues/68)) ([eb6fb43](https://github.com/Einlanzerous/construct-server/commit/eb6fb433f2f39fec530f8999da2ce4aef02fbc4c))

## [4.8.0](https://github.com/Einlanzerous/construct-server/compare/v4.7.0...v4.8.0) (2026-07-18)


### Features

* **interlock:** add Interlock web + worker to the stack (ITLK-18) ([#66](https://github.com/Einlanzerous/construct-server/issues/66)) ([64ecb70](https://github.com/Einlanzerous/construct-server/commit/64ecb70ffe50c37c423c315f61932304d58f39df))


### Bug Fixes

* **ollama:** rename OLLAMA_NUM_CTX to OLLAMA_CONTEXT_LENGTH ([#65](https://github.com/Einlanzerous/construct-server/issues/65)) ([e0f214d](https://github.com/Einlanzerous/construct-server/commit/e0f214d4ed7c77c3dbc29171a2a29f86baa356f3))

## [4.7.0](https://github.com/Einlanzerous/construct-server/compare/v4.6.0...v4.7.0) (2026-07-16)


### Features

* **aperture:** add Lyceum to the dashboard ([#63](https://github.com/Einlanzerous/construct-server/issues/63)) ([800f982](https://github.com/Einlanzerous/construct-server/commit/800f98210871a6bf577b74dce4ed6accf8a353ac))
* **lyceum:** enable household accounts on the reader core (LYCM-804) ([#61](https://github.com/Einlanzerous/construct-server/issues/61)) ([e9e5713](https://github.com/Einlanzerous/construct-server/commit/e9e5713d2805336237fae9ef20d3b829f1789361))


### Bug Fixes

* **db:** don't blank a role when its password env is empty (SERV-33/40) ([#64](https://github.com/Einlanzerous/construct-server/issues/64)) ([c977bde](https://github.com/Einlanzerous/construct-server/commit/c977bde4f19d0eda7e15751d188f08590030f219))

## [4.6.0](https://github.com/Einlanzerous/construct-server/compare/v4.5.1...v4.6.0) (2026-07-12)


### Features

* **edge:** Zero Gravity hybrid edge — Traefik split entrypoints + Cloudflare tunnel + Access (SERV-19/20/23/24/25) ([#53](https://github.com/Einlanzerous/construct-server/issues/53)) ([6644a7f](https://github.com/Einlanzerous/construct-server/commit/6644a7f975f03aadf3b27bcd8ae0875ec2a0111f))
* **lyceum:** add Lyceum service to the construct stack (LYCM-61) ([#56](https://github.com/Einlanzerous/construct-server/issues/56)) ([1285856](https://github.com/Einlanzerous/construct-server/commit/12858565ddad6db0e57f7ef84c63c1b02975057f))
* **lyceum:** wire the Bindery acquirer (LYCM-76) ([#59](https://github.com/Einlanzerous/construct-server/issues/59)) ([3352d95](https://github.com/Einlanzerous/construct-server/commit/3352d9570f63eef4bf87fc2863c4d740ea9414cc))
* **purser:** deploy Purser service + provision its database (SERV-33/37) ([#58](https://github.com/Einlanzerous/construct-server/issues/58)) ([d68d19a](https://github.com/Einlanzerous/construct-server/commit/d68d19a3e51c104b48f6cd000a7de6086a408779))

## [4.5.1](https://github.com/Einlanzerous/construct-server/compare/v4.5.0...v4.5.1) (2026-07-02)


### Bug Fixes

* **argosy:** commit /media-ssd Library-2 bind + compose-drift guardrail ([#52](https://github.com/Einlanzerous/construct-server/issues/52)) ([37389e6](https://github.com/Einlanzerous/construct-server/commit/37389e6d9343e2f47dc53f8237381563c0eb7b10))
* **centrifuge:** use 127.0.0.1 in frontend healthcheck (CTFG-60) ([3436e52](https://github.com/Einlanzerous/construct-server/commit/3436e520d541b8a4d77571ffaddd18e49c011a93))

## [4.5.0](https://github.com/Einlanzerous/construct-server/compare/v4.4.1...v4.5.0) (2026-06-21)


### Features

* wire up copyparty for argosy media library (SERV-5) ([#49](https://github.com/Einlanzerous/construct-server/issues/49)) ([70d5f2a](https://github.com/Einlanzerous/construct-server/commit/70d5f2aa1d4b315adfa8b63d7a5404bf819eb671))

## [4.4.1](https://github.com/Einlanzerous/construct-server/compare/v4.4.0...v4.4.1) (2026-06-21)


### Bug Fixes

* pass ARGOSY_DB_PASSWORD into postgres (init-db) ([#47](https://github.com/Einlanzerous/construct-server/issues/47)) ([9ed96ec](https://github.com/Einlanzerous/construct-server/commit/9ed96ec938e38b5b4e0e11e4e4b9adc5983216d4))

## [4.4.0](https://github.com/Einlanzerous/construct-server/compare/v4.3.1...v4.4.0) (2026-06-21)


### Features

* add argosy (media streaming) to the stack + aperture ([#45](https://github.com/Einlanzerous/construct-server/issues/45)) ([abb072c](https://github.com/Einlanzerous/construct-server/commit/abb072c622dd16b5bfc418448af77a7abb739c25))

## [4.3.1](https://github.com/Einlanzerous/construct-server/compare/v4.3.0...v4.3.1) (2026-06-13)


### Bug Fixes

* some centrifuge adjustments ([cd55fcc](https://github.com/Einlanzerous/construct-server/commit/cd55fcc4988bdf8038829e118c8a536bce372656))

## [4.3.0](https://github.com/Einlanzerous/construct-server/compare/v4.2.0...v4.3.0) (2026-06-10)


### Features

* add centrifuge-web service + Aperture tile (CTFG-38) ([#42](https://github.com/Einlanzerous/construct-server/issues/42)) ([fe9f824](https://github.com/Einlanzerous/construct-server/commit/fe9f824c6802c9061b06bad51164a3b6e11b3f50))

## [4.2.0](https://github.com/Einlanzerous/construct-server/compare/v4.1.0...v4.2.0) (2026-06-08)


### Features

* **aperture:** pass through AMD GPU for amd-smi monitoring ([d6c7b95](https://github.com/Einlanzerous/construct-server/commit/d6c7b950da14d149d8657cbd088e71763306962a))
* deploy centrifuge newsletter-curation service (CTFG-25) ([#41](https://github.com/Einlanzerous/construct-server/issues/41)) ([fd2c5e3](https://github.com/Einlanzerous/construct-server/commit/fd2c5e3ba4df18aecb3443881566ad7bdcc1d1c4))
* Incorporate status only widgets ([75076bf](https://github.com/Einlanzerous/construct-server/commit/75076bfbdd35bd86ab6569ed71f6a3113d6cddcb))
* **servo-signal:** mount PRINCIPLES.md for the /principles endpoint ([887c15f](https://github.com/Einlanzerous/construct-server/commit/887c15f4384ab2fb3298edadb1effeb6660e23b7))


### Bug Fixes

* backfill compose env drift (WEBHOOK_URL, IL_GH_PAT remap) ([d73a1de](https://github.com/Einlanzerous/construct-server/commit/d73a1deefdcdbdfebca2f7b32a301f02b16cfa04))
* **servo-signal:** pin PRINCIPLES.md bind mount to absolute host path ([be86871](https://github.com/Einlanzerous/construct-server/commit/be868710e2b76b30543686965d753635c293f61d))

## [4.1.0](https://github.com/Einlanzerous/construct-server/compare/v4.0.0...v4.1.0) (2026-05-18)


### Features

* **bakeoff:** add gpt-oss:20b as 5th generator and 3rd judge ([441f9b8](https://github.com/Einlanzerous/construct-server/commit/441f9b874fdc41b01aa48d189cee1ff143003131))
* **ollama:** raise default num_ctx to 64K via OLLAMA_NUM_CTX ([6017624](https://github.com/Einlanzerous/construct-server/commit/6017624539b6a31a5075686feb3f6e03c27bb5b2))

## [4.0.0](https://github.com/Einlanzerous/construct-server/compare/v3.0.0...v4.0.0) (2026-05-16)


### ⚠ BREAKING CHANGES

* requires AMD GPU and kernel 6.12+. The server role will purge Nvidia/CUDA packages on first run.

### Features

* **bakeoff:** add Claude Code vs local LLM benchmarking harness ([ab3d735](https://github.com/Einlanzerous/construct-server/commit/ab3d7352f9b576bbb924cc8619bc2bb7aecb6421))
* Migrate from Nvidia RTX 3080 to AMD Radeon AI PRO R9700 ([54c3614](https://github.com/Einlanzerous/construct-server/commit/54c3614d1d401168e241cb66ce991d8f84f1e5a1))

## [3.0.0](https://github.com/Einlanzerous/construct-server/compare/v2.2.0...v3.0.0) (2026-05-13)


### ⚠ BREAKING CHANGES

* vox-loop, sliding-sync, and caddy containers are removed. The vox_loop and syncv3 databases still exist on the running postgres volume and the root-level vox-loop/ runtime dir (owned by root) needs a manual cleanup after the stack is brought down.

### Features

* Add uv/bun/claude-code to ansible common role, audit cleanup ([6ef5db2](https://github.com/Einlanzerous/construct-server/commit/6ef5db2da7e36e9530a897170fcff22e8f915753))
* Remove vox-loop / Matrix stack ([34f2e07](https://github.com/Einlanzerous/construct-server/commit/34f2e07e85bac453b2198010aacf1e00c2b2aabe))


### Bug Fixes

* Silence ansible-lint command-instead-of-module on uv/bun installers ([2237766](https://github.com/Einlanzerous/construct-server/commit/2237766f14fb9b8a9cde17a5f0d5dfc064f4b527))

## [2.2.0](https://github.com/Einlanzerous/construct-server/compare/v2.1.0...v2.2.0) (2026-05-11)


### Features

* Update plumbing for vikunja replacement, switchyard ([2b37fa4](https://github.com/Einlanzerous/construct-server/commit/2b37fa413e5746cbf97ffe5b3481c0336ef9e089))


### Bug Fixes

* Small tweak to MCP json ([eb03ab5](https://github.com/Einlanzerous/construct-server/commit/eb03ab59fc162e8393249bd0d4fe48feb56daa9c))
* Variable name got changed ([c1f4dba](https://github.com/Einlanzerous/construct-server/commit/c1f4dba8ff373e0aeee8efd85904ced2d298b0f3))

## [2.1.0](https://github.com/Einlanzerous/construct-server/compare/v2.0.0...v2.1.0) (2026-04-19)


### Features

* imperium-loop phase 3 implemented ([ded3652](https://github.com/Einlanzerous/construct-server/commit/ded365229d91c50f017aa8784dd939855aa994e0))
* Updates to repo around docs, fixing sunshine, explaining new automation ([7b0830a](https://github.com/Einlanzerous/construct-server/commit/7b0830a90b2e3b7c7c32e2768d1069c7411ae1ac))

## [2.0.0](https://github.com/Einlanzerous/construct-server/compare/v1.11.3...v2.0.0) (2026-03-25)


### ⚠ BREAKING CHANGES

* migrate secrets to sops and add sunshine streaming support

### Features

* Accept trigger jobs from other repos ([408f466](https://github.com/Einlanzerous/construct-server/commit/408f466ebba889294af5ec501a1ef0e57a1765b2))
* Actually expose services and show links via homer ([822a844](https://github.com/Einlanzerous/construct-server/commit/822a8442f2b2be7c5da94fa98bd8ebbb924a3cfa))
* Add Aperture support ([b3e9c13](https://github.com/Einlanzerous/construct-server/commit/b3e9c131d47ee284cb5d88c09e069bc6ecdcd94b))
* Add Semaphore UI, and clean up some of the homer dashboard view ([28762c0](https://github.com/Einlanzerous/construct-server/commit/28762c052f563c2d452bb326676519e360e6cf10))
* Add steam big picture mode to server ([16c9bbd](https://github.com/Einlanzerous/construct-server/commit/16c9bbdf4c0eeb7bc553cf6086d5ffe7dd469930))
* DRY up roles, add ansible-lint CI, fix p10k templating, and parameterize github runner version ([1818cba](https://github.com/Einlanzerous/construct-server/commit/1818cbac26ff6c10af57a5c54339d0ec891029c2))
* Implement sliding-sync and caddy to support Element X ([75f20c4](https://github.com/Einlanzerous/construct-server/commit/75f20c42d2941172381321481f36d3dff64bda73))
* migrate secrets to sops and add sunshine streaming support ([934f462](https://github.com/Einlanzerous/construct-server/commit/934f462bc60551e3ead2b8b9887d865b44c7734f))
* model updates for ansible, include pruning ([507427f](https://github.com/Einlanzerous/construct-server/commit/507427f00c894260a4b9c2d4b14fb5eada932548))
* New services added (vox-loop, cook-book), docker network, postgres, and some text updates ([db1f8a7](https://github.com/Einlanzerous/construct-server/commit/db1f8a703d45600c5a0ba42daa58691e00f434e6))
* Support new aperture hrefs ([c9c09f3](https://github.com/Einlanzerous/construct-server/commit/c9c09f3bfb15164105843627121183f0052994e1))
* Support signing into ghcr via ansible ([94787dd](https://github.com/Einlanzerous/construct-server/commit/94787dd8d5c20af58447cf6f5ed0032aa6a3128b))
* support work laptop ([749a373](https://github.com/Einlanzerous/construct-server/commit/749a373a44d75a0d6c7f5dbd95c5bd1e9b0fc0ef))
* Use env secrets instead of repo ([873f5e1](https://github.com/Einlanzerous/construct-server/commit/873f5e16ea486e1cd41cbac1646242c66e90bd77))


### Bug Fixes

* Add ansible task for semaphore commands ([8ddc7ef](https://github.com/Einlanzerous/construct-server/commit/8ddc7efab2dddf8b715d5a167a54e74b19b52b5d))
* Add new check connection base line check for sunshine ([54072d3](https://github.com/Einlanzerous/construct-server/commit/54072d315c2a7fec6f1bd5ea8e97a84cd19e15b7))
* Add render group ([866b5d3](https://github.com/Einlanzerous/construct-server/commit/866b5d31759d5f40573627d5fe7ca60062dad192))
* Add Xorg to run on nvidia with customEDID, ensure neccessary components are installed ([e169cc0](https://github.com/Einlanzerous/construct-server/commit/e169cc0362dc783fba944f07f0d45a9861adaca6))
* Additional capabilities errors ([4e34fb1](https://github.com/Einlanzerous/construct-server/commit/4e34fb187ec9854df69aec202941be478f46e269))
* Address ansible script ability to generate edid ([04b5a83](https://github.com/Einlanzerous/construct-server/commit/04b5a83a80bff44dcc182bd95b53c6f788b1e478))
* address ansible-lint errors ([ee2cad0](https://github.com/Einlanzerous/construct-server/commit/ee2cad08213fdb050c93c830e8f58f7ec7117131))
* address container errors ([ff49521](https://github.com/Einlanzerous/construct-server/commit/ff4952123b807a85c8dc177d1d4a82cdac2e1e4c))
* address container errors the other direction ([abaca17](https://github.com/Einlanzerous/construct-server/commit/abaca173f0d9de614a5decf08c2384a49627baa6))
* address error on archive command ([f8bc55e](https://github.com/Einlanzerous/construct-server/commit/f8bc55ef9768d3eb735f8943e26120839639dcc1))
* Address permissions errors, set wayland var, and have systemd user daemon reload ([6112358](https://github.com/Einlanzerous/construct-server/commit/6112358569af8ac29730f37df3971184795d4b0d))
* Address serverside sunshine error ([4b7aac0](https://github.com/Einlanzerous/construct-server/commit/4b7aac0db59be5ee23c849c32b84112e1470b59e))
* Address Sunshine user session ([e538faa](https://github.com/Einlanzerous/construct-server/commit/e538faae1ff8785f9413ffda247d94f13d25010c))
* Address typo in config around DB for semaphore ([73e8b06](https://github.com/Einlanzerous/construct-server/commit/73e8b065043f924c5060fb53f4a4f6fbf14df4e3))
* Better handle errors on cli install ([5b68cfa](https://github.com/Einlanzerous/construct-server/commit/5b68cfa6678134609ee6a9318776e92e8ea26516))
* Better handle talking to postgres ([78780ee](https://github.com/Einlanzerous/construct-server/commit/78780ee0346094c5ae0f1521b315f579622ef462))
* better support db init conditions ([a1f909e](https://github.com/Einlanzerous/construct-server/commit/a1f909e4068ac7b43ea55b6570fd00b299a9c4fe))
* CI fixes ([5846bdd](https://github.com/Einlanzerous/construct-server/commit/5846bdd0e4577b9b6bbc04d8da589d58242b286e))
* CI fixes ([9127dfe](https://github.com/Einlanzerous/construct-server/commit/9127dfe15e4b967a1e38d7bf3a242cc8a13b93de))
* correct port for vox-loop ([36bb577](https://github.com/Einlanzerous/construct-server/commit/36bb577f61ccb87bd38c60092396292fe5860670))
* Ensure docker network created before docker up ([4b6870d](https://github.com/Einlanzerous/construct-server/commit/4b6870d52a03411aabad4855135afde2ca4be1d5))
* Ensure node is at least version 24 ([754138b](https://github.com/Einlanzerous/construct-server/commit/754138b85ed9de91ebe8c0d2b706b569ed996b19))
* Fix volume issue in docker-compose ([a50f2be](https://github.com/Einlanzerous/construct-server/commit/a50f2be7b502964467a15a50895976382f1e3683))
* forever caddy, move port to 8008 ([e2c74cf](https://github.com/Einlanzerous/construct-server/commit/e2c74cfae0efbedf25a0437e1b1965395bb017fb))
* formatting issues ([9214c65](https://github.com/Einlanzerous/construct-server/commit/9214c65a60e6a40e7aaad2a91dd45e7489ba975a))
* Have service cook_book get correct port number ([0ee708d](https://github.com/Einlanzerous/construct-server/commit/0ee708d345a687d94e071be8526534ab103559c2))
* Have service cook_book get correct port number ([fe4f387](https://github.com/Einlanzerous/construct-server/commit/fe4f387c7f2a986a520c6dded86ee578024e5286))
* linter fixes ([da1927c](https://github.com/Einlanzerous/construct-server/commit/da1927c1d9bd549f4581cd576e61eddd04e8d135))
* Make db init idempotent ([710b7d5](https://github.com/Einlanzerous/construct-server/commit/710b7d585b170fbde9a2fa15ac21c8ad19dfe863))
* Missed some conditionals ([1d6f20e](https://github.com/Einlanzerous/construct-server/commit/1d6f20e2ff86fd3fc8dc24fc2aacdcdaff6318a5))
* more caddy fixes ([de7902a](https://github.com/Einlanzerous/construct-server/commit/de7902a5380a5d6efeefba10264045d7ed02f586))
* more caddy fixes ([4c68f6c](https://github.com/Einlanzerous/construct-server/commit/4c68f6ce015d96fe99c85d84bbd48a00cf00b819))
* Need to use named volumes ([02286f8](https://github.com/Einlanzerous/construct-server/commit/02286f826caf2dfeac525eeefd290166b3a0f15d))
* Order of operations for matrix syn paths ([c07bb86](https://github.com/Einlanzerous/construct-server/commit/c07bb868a4af581d3425655f93289b026e9a168e))
* pipe correctly ([3858a71](https://github.com/Einlanzerous/construct-server/commit/3858a719223ee21a13d2f2244baa52fd4d7d4e6d))
* Properly grab new images for managed services only ([5a5a26e](https://github.com/Einlanzerous/construct-server/commit/5a5a26ec7954e60034df634cbedc7009f8f8b0e2))
* Resolve connection issue with postgres for vox-loop ([c2f2481](https://github.com/Einlanzerous/construct-server/commit/c2f2481a7865208ab748b549c5d311ae76329d3a))
* Server should not have power saving when it has a fake monitor connected ([15bf0d7](https://github.com/Einlanzerous/construct-server/commit/15bf0d7de32a3300988d70e4e40c01e2b5f0a1a2))
* Skip verify on sunshine ([7f0c3b5](https://github.com/Einlanzerous/construct-server/commit/7f0c3b5a051c6684c1765b4e0229365a85de4228))
* small errors need to be fixed ([b826280](https://github.com/Einlanzerous/construct-server/commit/b826280b68816b1546cee582605497f6c9fcb448))
* Small user change ([3e193dd](https://github.com/Einlanzerous/construct-server/commit/3e193dd435b0ab23c6f26afdd49cabaf93b00803))
* still missing order, fixed in compose ([bee8add](https://github.com/Einlanzerous/construct-server/commit/bee8addae6115442640570804d207cf3df3d6576))
* update caddy to match vox-loop ([228066e](https://github.com/Einlanzerous/construct-server/commit/228066e7b9b284e89c237793f5a59f39bd6f39ac))
* Update tags to enable faster ansible processing for sunshine tag, tasks successfully running now ([2832471](https://github.com/Einlanzerous/construct-server/commit/283247155a29e174928ff6e49de80a761ecf2865))
* Use github variable single file for secrets ([d69824f](https://github.com/Einlanzerous/construct-server/commit/d69824fea4f2a0137e06f2dcb37c804da31caf02))
* Verified sunshine boots up and appears to work correctly ([41a517b](https://github.com/Einlanzerous/construct-server/commit/41a517be129d3a6d9e15f4c38bfb3ce11ad91c14))
* workflow updates should trigger deploys to construct ([f325570](https://github.com/Einlanzerous/construct-server/commit/f325570e9b7dba94c843246f46e5b5601251673a))

## [1.11.3](https://github.com/Einlanzerous/construct-server/compare/v1.11.2...v1.11.3) (2026-03-25)


### Bug Fixes

* Add new check connection base line check for sunshine ([54072d3](https://github.com/Einlanzerous/construct-server/commit/54072d315c2a7fec6f1bd5ea8e97a84cd19e15b7))

## [1.11.2](https://github.com/Einlanzerous/construct-server/compare/v1.11.1...v1.11.2) (2026-03-24)


### Bug Fixes

* Skip verify on sunshine ([7f0c3b5](https://github.com/Einlanzerous/construct-server/commit/7f0c3b5a051c6684c1765b4e0229365a85de4228))

## [1.11.1](https://github.com/Einlanzerous/construct-server/compare/v1.11.0...v1.11.1) (2026-03-21)


### Bug Fixes

* linter fixes ([da1927c](https://github.com/Einlanzerous/construct-server/commit/da1927c1d9bd549f4581cd576e61eddd04e8d135))

## [1.11.0](https://github.com/Einlanzerous/construct-server/compare/v1.10.1...v1.11.0) (2026-03-15)


### Features

* Support new aperture hrefs ([c9c09f3](https://github.com/Einlanzerous/construct-server/commit/c9c09f3bfb15164105843627121183f0052994e1))

## [1.10.1](https://github.com/Einlanzerous/construct-server/compare/v1.10.0...v1.10.1) (2026-03-12)


### Bug Fixes

* address container errors ([ff49521](https://github.com/Einlanzerous/construct-server/commit/ff4952123b807a85c8dc177d1d4a82cdac2e1e4c))
* address container errors the other direction ([abaca17](https://github.com/Einlanzerous/construct-server/commit/abaca173f0d9de614a5decf08c2384a49627baa6))

## [1.10.0](https://github.com/Einlanzerous/construct-server/compare/v1.9.0...v1.10.0) (2026-03-12)


### Features

* Add Aperture support ([b3e9c13](https://github.com/Einlanzerous/construct-server/commit/b3e9c131d47ee284cb5d88c09e069bc6ecdcd94b))

## [1.9.0](https://github.com/Einlanzerous/construct-server/compare/v1.8.0...v1.9.0) (2026-03-02)


### Features

* model updates for ansible, include pruning ([507427f](https://github.com/Einlanzerous/construct-server/commit/507427f00c894260a4b9c2d4b14fb5eada932548))


### Bug Fixes

* address ansible-lint errors ([ee2cad0](https://github.com/Einlanzerous/construct-server/commit/ee2cad08213fdb050c93c830e8f58f7ec7117131))

## [1.8.0](https://github.com/Einlanzerous/construct-server/compare/v1.7.6...v1.8.0) (2026-02-27)


### Features

* DRY up roles, add ansible-lint CI, fix p10k templating, and parameterize github runner version ([1818cba](https://github.com/Einlanzerous/construct-server/commit/1818cbac26ff6c10af57a5c54339d0ec891029c2))


### Bug Fixes

* CI fixes ([5846bdd](https://github.com/Einlanzerous/construct-server/commit/5846bdd0e4577b9b6bbc04d8da589d58242b286e))
* CI fixes ([9127dfe](https://github.com/Einlanzerous/construct-server/commit/9127dfe15e4b967a1e38d7bf3a242cc8a13b93de))

## [1.7.6](https://github.com/Einlanzerous/construct-server/compare/v1.7.5...v1.7.6) (2026-02-18)


### Bug Fixes

* forever caddy, move port to 8008 ([e2c74cf](https://github.com/Einlanzerous/construct-server/commit/e2c74cfae0efbedf25a0437e1b1965395bb017fb))

## [1.7.5](https://github.com/Einlanzerous/construct-server/compare/v1.7.4...v1.7.5) (2026-02-18)


### Bug Fixes

* more caddy fixes ([de7902a](https://github.com/Einlanzerous/construct-server/commit/de7902a5380a5d6efeefba10264045d7ed02f586))
* more caddy fixes ([4c68f6c](https://github.com/Einlanzerous/construct-server/commit/4c68f6ce015d96fe99c85d84bbd48a00cf00b819))

## [1.7.4](https://github.com/Einlanzerous/construct-server/compare/v1.7.3...v1.7.4) (2026-02-18)


### Bug Fixes

* Order of operations for matrix syn paths ([c07bb86](https://github.com/Einlanzerous/construct-server/commit/c07bb868a4af581d3425655f93289b026e9a168e))
* still missing order, fixed in compose ([bee8add](https://github.com/Einlanzerous/construct-server/commit/bee8addae6115442640570804d207cf3df3d6576))

## [1.7.3](https://github.com/Einlanzerous/construct-server/compare/v1.7.2...v1.7.3) (2026-02-17)


### Bug Fixes

* update caddy to match vox-loop ([228066e](https://github.com/Einlanzerous/construct-server/commit/228066e7b9b284e89c237793f5a59f39bd6f39ac))

## [1.7.2](https://github.com/Einlanzerous/construct-server/compare/v1.7.1...v1.7.2) (2026-02-17)


### Bug Fixes

* pipe correctly ([3858a71](https://github.com/Einlanzerous/construct-server/commit/3858a719223ee21a13d2f2244baa52fd4d7d4e6d))

## [1.7.1](https://github.com/Einlanzerous/construct-server/compare/v1.7.0...v1.7.1) (2026-02-17)


### Bug Fixes

* better support db init conditions ([a1f909e](https://github.com/Einlanzerous/construct-server/commit/a1f909e4068ac7b43ea55b6570fd00b299a9c4fe))
* Missed some conditionals ([1d6f20e](https://github.com/Einlanzerous/construct-server/commit/1d6f20e2ff86fd3fc8dc24fc2aacdcdaff6318a5))

## [1.7.0](https://github.com/Einlanzerous/construct-server/compare/v1.6.4...v1.7.0) (2026-02-17)


### Features

* Implement sliding-sync and caddy to support Element X ([75f20c4](https://github.com/Einlanzerous/construct-server/commit/75f20c42d2941172381321481f36d3dff64bda73))


### Bug Fixes

* Make db init idempotent ([710b7d5](https://github.com/Einlanzerous/construct-server/commit/710b7d585b170fbde9a2fa15ac21c8ad19dfe863))
* Small user change ([3e193dd](https://github.com/Einlanzerous/construct-server/commit/3e193dd435b0ab23c6f26afdd49cabaf93b00803))

## [1.6.4](https://github.com/Einlanzerous/construct-server/compare/v1.6.3...v1.6.4) (2026-02-17)


### Bug Fixes

* correct port for vox-loop ([36bb577](https://github.com/Einlanzerous/construct-server/commit/36bb577f61ccb87bd38c60092396292fe5860670))
* formatting issues ([9214c65](https://github.com/Einlanzerous/construct-server/commit/9214c65a60e6a40e7aaad2a91dd45e7489ba975a))

## [1.6.3](https://github.com/Einlanzerous/construct-server/compare/v1.6.2...v1.6.3) (2026-02-17)


### Bug Fixes

* Better handle talking to postgres ([78780ee](https://github.com/Einlanzerous/construct-server/commit/78780ee0346094c5ae0f1521b315f579622ef462))

## [1.6.2](https://github.com/Einlanzerous/construct-server/compare/v1.6.1...v1.6.2) (2026-02-17)


### Bug Fixes

* Need to use named volumes ([02286f8](https://github.com/Einlanzerous/construct-server/commit/02286f826caf2dfeac525eeefd290166b3a0f15d))

## [1.6.1](https://github.com/Einlanzerous/construct-server/compare/v1.6.0...v1.6.1) (2026-02-17)


### Bug Fixes

* Resolve connection issue with postgres for vox-loop ([c2f2481](https://github.com/Einlanzerous/construct-server/commit/c2f2481a7865208ab748b549c5d311ae76329d3a))

## [1.6.0](https://github.com/Einlanzerous/construct-server/compare/v1.5.1...v1.6.0) (2026-02-17)


### Features

* Use env secrets instead of repo ([873f5e1](https://github.com/Einlanzerous/construct-server/commit/873f5e16ea486e1cd41cbac1646242c66e90bd77))


### Bug Fixes

* Have service cook_book get correct port number ([0ee708d](https://github.com/Einlanzerous/construct-server/commit/0ee708d345a687d94e071be8526534ab103559c2))
* Have service cook_book get correct port number ([fe4f387](https://github.com/Einlanzerous/construct-server/commit/fe4f387c7f2a986a520c6dded86ee578024e5286))

## [1.5.1](https://github.com/Einlanzerous/construct-server/compare/v1.5.0...v1.5.1) (2026-02-17)


### Bug Fixes

* Properly grab new images for managed services only ([5a5a26e](https://github.com/Einlanzerous/construct-server/commit/5a5a26ec7954e60034df634cbedc7009f8f8b0e2))

## [1.5.0](https://github.com/Einlanzerous/construct-server/compare/v1.4.1...v1.5.0) (2026-02-17)


### Features

* Accept trigger jobs from other repos ([408f466](https://github.com/Einlanzerous/construct-server/commit/408f466ebba889294af5ec501a1ef0e57a1765b2))

## [1.4.1](https://github.com/Einlanzerous/construct-server/compare/v1.4.0...v1.4.1) (2026-02-17)


### Bug Fixes

* workflow updates should trigger deploys to construct ([f325570](https://github.com/Einlanzerous/construct-server/commit/f325570e9b7dba94c843246f46e5b5601251673a))

## [1.4.0](https://github.com/Einlanzerous/construct-server/compare/v1.3.0...v1.4.0) (2026-02-17)


### Features

* Actually expose services and show links via homer ([822a844](https://github.com/Einlanzerous/construct-server/commit/822a8442f2b2be7c5da94fa98bd8ebbb924a3cfa))
* New services added (vox-loop, cook-book), docker network, postgres, and some text updates ([db1f8a7](https://github.com/Einlanzerous/construct-server/commit/db1f8a703d45600c5a0ba42daa58691e00f434e6))
* Support signing into ghcr via ansible ([94787dd](https://github.com/Einlanzerous/construct-server/commit/94787dd8d5c20af58447cf6f5ed0032aa6a3128b))


### Bug Fixes

* Ensure docker network created before docker up ([4b6870d](https://github.com/Einlanzerous/construct-server/commit/4b6870d52a03411aabad4855135afde2ca4be1d5))
* Use github variable single file for secrets ([d69824f](https://github.com/Einlanzerous/construct-server/commit/d69824fea4f2a0137e06f2dcb37c804da31caf02))

## [1.3.0](https://github.com/Einlanzerous/construct-server/compare/v1.2.1...v1.3.0) (2026-02-02)


### Features

* support work laptop ([749a373](https://github.com/Einlanzerous/construct-server/commit/749a373a44d75a0d6c7f5dbd95c5bd1e9b0fc0ef))


### Bug Fixes

* address error on archive command ([f8bc55e](https://github.com/Einlanzerous/construct-server/commit/f8bc55ef9768d3eb735f8943e26120839639dcc1))
* Better handle errors on cli install ([5b68cfa](https://github.com/Einlanzerous/construct-server/commit/5b68cfa6678134609ee6a9318776e92e8ea26516))

## [1.2.1](https://github.com/Einlanzerous/construct-server/compare/v1.2.0...v1.2.1) (2025-12-26)


### Bug Fixes

* Ensure node is at least version 24 ([754138b](https://github.com/Einlanzerous/construct-server/commit/754138b85ed9de91ebe8c0d2b706b569ed996b19))

## [1.2.0](https://github.com/Einlanzerous/construct-server/compare/v1.1.3...v1.2.0) (2025-12-20)


### Features

* Add steam big picture mode to server ([16c9bbd](https://github.com/Einlanzerous/construct-server/commit/16c9bbdf4c0eeb7bc553cf6086d5ffe7dd469930))


### Bug Fixes

* Server should not have power saving when it has a fake monitor connected ([15bf0d7](https://github.com/Einlanzerous/construct-server/commit/15bf0d7de32a3300988d70e4e40c01e2b5f0a1a2))

## [1.1.3](https://github.com/Einlanzerous/construct-server/compare/v1.1.2...v1.1.3) (2025-12-20)


### Bug Fixes

* Add render group ([866b5d3](https://github.com/Einlanzerous/construct-server/commit/866b5d31759d5f40573627d5fe7ca60062dad192))
* Add Xorg to run on nvidia with customEDID, ensure neccessary components are installed ([e169cc0](https://github.com/Einlanzerous/construct-server/commit/e169cc0362dc783fba944f07f0d45a9861adaca6))
* Address ansible script ability to generate edid ([04b5a83](https://github.com/Einlanzerous/construct-server/commit/04b5a83a80bff44dcc182bd95b53c6f788b1e478))
* Address permissions errors, set wayland var, and have systemd user daemon reload ([6112358](https://github.com/Einlanzerous/construct-server/commit/6112358569af8ac29730f37df3971184795d4b0d))
* small errors need to be fixed ([b826280](https://github.com/Einlanzerous/construct-server/commit/b826280b68816b1546cee582605497f6c9fcb448))
* Verified sunshine boots up and appears to work correctly ([41a517b](https://github.com/Einlanzerous/construct-server/commit/41a517be129d3a6d9e15f4c38bfb3ce11ad91c14))

## [1.1.2](https://github.com/Einlanzerous/construct-server/compare/v1.1.1...v1.1.2) (2025-12-19)


### Bug Fixes

* Add ansible task for semaphore commands ([8ddc7ef](https://github.com/Einlanzerous/construct-server/commit/8ddc7efab2dddf8b715d5a167a54e74b19b52b5d))
* Address typo in config around DB for semaphore ([73e8b06](https://github.com/Einlanzerous/construct-server/commit/73e8b065043f924c5060fb53f4a4f6fbf14df4e3))

## [1.1.1](https://github.com/Einlanzerous/construct-server/compare/v1.1.0...v1.1.1) (2025-12-19)


### Bug Fixes

* Fix volume issue in docker-compose ([a50f2be](https://github.com/Einlanzerous/construct-server/commit/a50f2be7b502964467a15a50895976382f1e3683))

## [1.1.0](https://github.com/Einlanzerous/construct-server/compare/v1.0.1...v1.1.0) (2025-12-19)


### Features

* Add Semaphore UI, and clean up some of the homer dashboard view ([28762c0](https://github.com/Einlanzerous/construct-server/commit/28762c052f563c2d452bb326676519e360e6cf10))


### Bug Fixes

* Additional capabilities errors ([4e34fb1](https://github.com/Einlanzerous/construct-server/commit/4e34fb187ec9854df69aec202941be478f46e269))
* Address Sunshine user session ([e538faa](https://github.com/Einlanzerous/construct-server/commit/e538faae1ff8785f9413ffda247d94f13d25010c))
* Update tags to enable faster ansible processing for sunshine tag, tasks successfully running now ([2832471](https://github.com/Einlanzerous/construct-server/commit/283247155a29e174928ff6e49de80a761ecf2865))

## [1.0.1](https://github.com/Einlanzerous/construct-server/compare/v1.0.0...v1.0.1) (2025-12-19)


### Bug Fixes

* Address serverside sunshine error ([4b7aac0](https://github.com/Einlanzerous/construct-server/commit/4b7aac0db59be5ee23c849c32b84112e1470b59e))

## 1.0.0 (2025-12-19)


### ⚠ BREAKING CHANGES

* migrate secrets to sops and add sunshine streaming support

### Features

* migrate secrets to sops and add sunshine streaming support ([934f462](https://github.com/Einlanzerous/construct-server/commit/934f462bc60551e3ead2b8b9887d865b44c7734f))
