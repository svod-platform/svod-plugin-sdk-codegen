# SVOD Plugin SDK Code Generator

Generate deterministic Rust clients from selected operations in a local OpenAPI 3.0/3.1 or Swagger 2.0 JSON/YAML contract. This is a developer tool for an integration plugin that calls an upstream HTTP API, not an SVOD dynamic-plugin RPC generator.

## Generate a client

Requires Ruby and its standard library. The generated Rust code uses `serde`, `serde_json` and this crate's runtime types. The generator runs from a source checkout; the Rust runtime types can be used as a Cargo dependency once the crate is released.

```sh
tmp=$(mktemp provider_sdk.inc.XXXXXX)
ruby generate.rb provider.json 'widget=GET /widgets/{id}' > "$tmp" && mv "$tmp" provider_sdk.inc
rm -f "$tmp"
ruby generate.rb --check provider_sdk.inc provider.json 'widget=GET /widgets/{id}'
```

Use a temporary output file and rename after successful generation in build scripts (see the [guide](docs/guide.md)). The generator reads local contracts, does not fetch external references or choose upstream endpoints, and emits only the operations requested.

## Use the generated module

In your integration crate:

```toml
svod-plugin-sdk-codegen = { version = "0.1", path = "../svod-plugin-sdk-codegen" }
serde = { version = "1", features = ["derive"] }
serde_json = "1"
```

Include the generated file with `include!("provider_sdk.inc")` from its containing Rust source module. Construct its `Client` with your own implementation of `svod_plugin_sdk_codegen::Transport`. The transport owns authentication, endpoint selection, URI encoding, redirects, deadlines, tracing and response-size limits.

See the [step-by-step guide](docs/guide.md) for a complete self-contained OpenAPI input, a fake transport for offline testing, schema support and output checking.

## Develop

```sh
ruby test_generate.rb
cargo test
```

The generator has Ruby tests; the runtime crate uses Rust edition 2024 and intentionally does not track a Cargo lockfile.

See the [SVOD workspace setup and dependency map](https://github.com/svod-platform/.github/blob/main/docs/workspace.md) for the full source checkout.

## License

Licensed under the [Apache License 2.0](LICENSE). See [NOTICE](NOTICE) for attribution.

Applications built on SVOD may optionally include the attribution **Powered by SVOD**.
