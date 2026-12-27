# Generate and use an upstream HTTP client

## Local contract example

Save the following as `provider.json`. This intentionally uses a static route and an empty request, so the generated method requires no request DTO.

```json
{
  "openapi": "3.1.0",
  "info": {"title": "Widget API", "version": "1.0.0"},
  "paths": {
    "/widgets": {
      "get": {
        "operationId": "listWidgets",
        "responses": {
          "200": {
            "description": "Widget labels",
            "content": {
              "application/json": {
                "schema": {"type": "array", "items": {"type": "string"}}
              }
            }
          }
        }
      }
    }
  }
}
```

Generate using the selector syntax (run from the generator checkout):

```sh
tmp=$(mktemp provider_sdk.inc.XXXXXX)
if ruby generate.rb provider.json 'widgets=GET /widgets' > "$tmp"; then
  mv "$tmp" provider_sdk.inc
else
  rm -f "$tmp"
  exit 1
fi
ruby generate.rb --check provider_sdk.inc provider.json 'widgets=GET /widgets'
```

Copy the checked output into your integration crate's `src/` directory, add the dependencies from the [README](../README.md) and include it inside a module. The generator produces a `Client::new`, a `widgets()` method, and `DtoWidgetsSuccess::Status200(Vec<String>)` for this contract.

## Offline transport example

This is a test double, not a production HTTP implementation. It verifies selection and returns declared JSON without sending a network request. In a Rust integration crate with the generated file next to the containing source:

```rust
mod provider {
    include!("provider_sdk.inc");
}

struct FakeTransport;

impl svod_plugin_sdk_codegen::Transport for FakeTransport {
    type Error = &'static str;

    async fn send(
        &self,
        request: svod_plugin_sdk_codegen::Request<'_>,
    ) -> Result<svod_plugin_sdk_codegen::Response, Self::Error> {
        if request.operation.method != "GET"
            || request.operation.path != "/widgets"
            || request.json.is_some()
        {
            return Err("unexpected request");
        }
        Ok(svod_plugin_sdk_codegen::Response {
            status: 200,
            body: br#"["sample"]"#.to_vec(),
        })
    }
}

// Call this from an async test or service handler.
async fn read_labels() -> Result<Vec<String>, provider::DtoWidgetsError<&'static str>> {
    let client = provider::Client::new(FakeTransport);
    match client.widgets().await? {
        provider::DtoWidgetsSuccess::Status200(labels) => Ok(labels),
    }
}
```

A production transport takes the configured trusted endpoint; appends the unencoded `request.path` components with correct per-segment encoding; encodes each query key/value independently, including repeated keys; applies authentication and sends `request.json` as JSON when present. Its response is bounded bytes plus the HTTP status, including documented error statuses. Refuse redirects you cannot safely authorize, rather than forwarding credentials to a different endpoint.

The generated client distinguishes documented success and error statuses, invalid requests, invalid response JSON, unexpected status, and transport failure. It cannot infer whether a timed-out mutation succeeded upstream. For schema types and generated naming, inspect the generated code and the [generator implementation](../generate.rb); the [runtime definitions](../src/lib.rs) and [fixture tests](../test_generate.rb) give the precise transport contract.

## Reference

Generate a Rust client from selected operations in a local OpenAPI 3.0/3.1 or Swagger 2.0 JSON or YAML contract. The generator needs Ruby and its standard library. The generated module uses `serde`, `serde_json`, and the `svod-plugin-sdk-codegen` Rust crate.

## Generate and check a client

From the generator directory, supply a local contract and the methods the plugin needs:

```sh
gen=generate.rb
contract=provider.json
output=provider_sdk.inc
set -- 'widget=GET /widgets/{id}' 'create_widget=POST /widgets'

tmp=$(mktemp "${output}.XXXXXX")
ruby "$gen" "$contract" "$@" > "$tmp" && mv "$tmp" "$output"
rm -f "$tmp"
ruby "$gen" --check "$output" "$contract" "$@"
ruby test_generate.rb
```

Run only the last two Ruby commands to check the checked-in generation. `--check` does not write files. The generated code has no paths or timestamps from the machine that ran the generator.

## Use in a plugin

Pass the generated `Client` a `svod_plugin_sdk_codegen::Transport`. The client turns typed inputs into a relative HTTP request, then returns the declared success or error variant for the upstream status. The transport URL-encodes each path and query component, adds the configured endpoint and credentials, and applies the plugin's redirect, timeout, and response size policies. Contract files cannot choose an upstream host or publish a plugin operation.

Import the generated module with `include!("provider_sdk.inc")`. Publish only the operations your manifest allows. Neither generation nor a successful request from the client changes `manifest.json` or registers routes.

## Supported shapes

- Specify each operation as `'rust_method_name=METHOD /contract/path'`. The path is the key under `paths`, without the OpenAPI server prefix or Swagger `basePath`.
- JSON request and response DTOs support primitives, arrays, objects, maps, string enums, and boolean literals. Same-document schema, parameter, request-body, and response references are supported. The generator rejects external and cyclic references; it never fetches a contract.
- Path parameters are scalar. Query parameters are scalar or repeated keys (`form` with `explode: true`, or Swagger `collectionFormat: multi`). Only explicit `2xx`, `4xx`, and `5xx` responses are supported. A response without a declared schema has no typed body.
- Unsupported shapes such as composed schemas, non-JSON bodies, and header parameters fail generation. The DTOs check types and required fields; they do not enforce format labels, numeric or length bounds, patterns, or contract defaults.
