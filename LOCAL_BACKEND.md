# Local backend startup

Start the existing Admin backend on `https://localhost:8787` with its trusted
local HTTPS certificate, then run `./run-local-web.ps1` from this directory.
The script uses the existing `http://localhost:5174` browser origin; both
developers need Flutter and the backend's local setup. No additional service is
required. The explicit `OPT_REAL_BACKEND=true` and `OPT_BACKEND_URL` command
continues to work.

`flutter run -d chrome` enables the real backend and defaults to the same HTTPS
address in web debug builds, but Flutter chooses a browser port dynamically.
It will work only if the Admin backend explicitly permits that exact origin.
Browser transport errors can also indicate a rejected origin or untrusted
certificate, not just a stopped backend. Do not allow arbitrary origins to fix
this. Until the Admin backend has a reviewed local-only origin policy, use the
script above.

For a physical Android device, provide `--dart-define=OPT_BACKEND_URL=https://...`
with a reachable host whose certificate the device trusts and whose name matches
the certificate. Device localhost is the device itself. A development CA can be
provided through the existing `OPT_DEBUG_CA_BASE64` option for Android debug
builds; keep certificate verification enabled. Other platforms and non-debug
web builds also require an explicit backend URL. The isolated demo remains
separately selectable with `OPT_ISOLATED_DEMO=true`.
