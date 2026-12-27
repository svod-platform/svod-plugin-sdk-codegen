# SVOD plugin SDK code generator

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

## License

Licensed under the [Apache License 2.0](LICENSE). See [NOTICE](NOTICE) for attribution.

Applications built on SVOD may optionally include the attribution **Powered by SVOD**.
