# Butaco voice chat

The prd Argo CD Application deploys the Go/TypeScript app and VOICEVOX CPU
engine in the `butaco-voice` namespace. The HTTPRoute exposes
`https://butaco.prd.butaco.net`; ExternalDNS creates its PowerDNS record.
The app calls Lemonade and VOICEVOX through ClusterIP Services.

`chart/values.yaml` `character` sets the persona, ASR vocabulary hint, VOICEVOX
speaker, UI name and credit, speech replacements, and hallucination list. The
chart renders it to the `butaco-character` ConfigMap as the app's
`CHARACTER_FILE`; a checksum annotation restarts the app when it changes. The
app rejects unknown keys at startup, so a typo shows as a failed rollout.

`character.football` makes the app fetch match facts for the listed ESPN team
IDs from ESPN's unofficial API every 30 minutes and append them to the system
prompt (ADR-0056). Requests carry only fixed league slugs and IDs, never user
speech. Removing the key disables the feature.

`chart/values.yaml` pins the app release tag and the official VOICEVOX 0.25.2 amd64
digest. VOICEVOX's entrypoint prints requests containing the synthesis text,
so the container redirects stdout and stderr to `/dev/null`. Inspect Pod and
node log files after deployment to confirm no conversation text is retained.
Kubernetes uses the image user's UID/GID 1000 directly to avoid a `gosu` startup
stall observed on the Ubuntu 26.04 worker with kernel `7.0.0-42-generic`.

The route, API, and browser use a 120-second conversation deadline. The API
rejects input over 2 MiB and responses over 2 MiB. The UI requires HTTPS for
Safari microphone access.

Authelia on `idp1` gates the route and admits the groups listed in
`authelia_access_rules`; a NetworkPolicy keeps other Pods from bypassing it. When
the 8-hour session expires on an open page, the UI offers a button that reloads
the page to log in again. It detects expiry by the `401` that Authelia returns
to requests accepting JSON, so keep `accept` in `headersToExtAuth`.
