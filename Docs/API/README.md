# Backend API specs

Put the backend team's API description here. Agents read this folder but never edit it.

Accepted formats:
- OpenAPI / Swagger: `openapi.yaml` or `openapi.json` (best: has field types and examples)
- Postman collection: `*.postman_collection.json`
- A plain list in Markdown: method, path, request fields, response fields with types, errors

Then either name the file in `CLAUDE.md` ("API spec") or pass it per feature:
`/ios-feature design-src/app.jsx Favorites api=Docs/API/openapi.yaml`

No spec yet? Leave this folder empty. Features are built mock-first, and every guessed
endpoint is marked `API-PENDING` in `Core/` until the real spec arrives.
