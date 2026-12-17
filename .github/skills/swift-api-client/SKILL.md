---
name: swift-api-client
description: Add or change a typed call to a backend endpoint from a Swift package - request, Codable model, error mapping, and a test with a stubbed transport.
---

<!-- Managed by dev-standards (stacks/swiftui/skills/swift-api-client/SKILL.md). Edit it in https://github.com/omkarchorghe16/dev-standards and run sync.sh; local edits are overwritten. -->

# Swift API client workflow

## Conventions

- One `APIClient` (struct, `Sendable`) holds the base URL and an `HTTPTransport` (a protocol over `URLSession`), so tests
  inject a stub. Services are small types that build the path and decode the answer; they do not know `URLSession`.
- `get`, `put`, `post` and `delete` are generic: `try await client.get([Sector].self, path: "/api/research/sectors",
  query: ["market": "US"])`.
- A non-2xx answer becomes `APIError.server(status:message:requestID:)`, with the message read from the service's
  problem-detail JSON (`detail`, then `title`) and the `X-Request-ID` header, so a failure can be found in the logs.
  Network failures become `APIError.network`. A decoding failure becomes `APIError.decoding` and names the path.
- Dates decode with a tolerant ISO 8601 decoder (with and without fractional seconds, with or without a zone).
- Never log bodies. Timeouts are set on the request (30 seconds by default; longer only for AI calls).

## Steps

1. Read the endpoint in `docs/api-reference.md` of the backend (parameters, body, status codes).
2. Add the model (all optional fields optional) and the service method.
3. Add a test in the package: a stub transport returning a real, trimmed answer as a fixture, asserting the URL, the
   method and the decoded value; one for an error status and one for a malformed body.
4. If the backend contract is unclear, run one live call against the Dev environment and trim its answer into the fixture.
5. Update `docs/code-map.md` and run `bash scripts/check-docs.sh`.

## Observability

Follow `observability.instructions.md`: decide how this would fail, and add or update the metric and dashboard panel that
shows it, or state why none is needed.
