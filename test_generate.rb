# frozen_string_literal: true

require 'json'
require 'minitest/autorun'
require 'open3'
require 'rbconfig'
require 'tmpdir'

class GeneratorTest < Minitest::Test
  GENERATOR = File.join(__dir__, 'generate.rb')
  SWAGGER = <<~YAML.freeze
    swagger: '2.0'
    basePath: /v1
    consumes: [application/json]
    produces: [application/json]
    paths:
      /widgets:
        post:
          operationId: createWidget
          parameters:
            - name: input
              in: body
              required: true
              schema: { '$ref': '#/definitions/Widget~1Request' }
            - name: filter
              in: query
              type: array
              collectionFormat: multi
              items: { type: integer, format: int32 }
          responses:
            '201': { description: Created, schema: { type: string } }
            '409': { '$ref': '#/responses/Conflict' }
    definitions:
      Widget/Request:
        type: object
        required: [enabled]
        properties:
          enabled: { type: boolean }
    responses:
      Conflict:
        description: Conflict
        schema: { type: string }
  YAML

  def invoke(*args)
    Open3.capture3(RbConfig.ruby, GENERATOR, *args)
  end

  def fixture(source, *opts)
    Dir.mktmpdir do |dir|
      path = File.join(dir, 'swagger.yaml')
      File.write(path, source)
      invoke(path, 'create_widget=POST /widgets', *opts)
    end
  end

  def test_openapi_selection_order_is_immaterial
    Dir.mktmpdir do |dir|
      contract = File.join(dir, 'provider.json')
      generated = File.join(dir, 'client.rs')
      File.write(contract, JSON.generate({
        openapi: '3.1.0',
        paths: %w[/widgets /stores].to_h do |route|
          [route, { get: { responses: { '200' => { description: 'ok' } } } }]
        end,
      }))
      selection = ['widgets=GET /widgets', 'stores=GET /stores']
      source, stderr, status = invoke(contract, *selection)
      assert status.success?, stderr
      File.write(generated, source)
      _, stderr, status = invoke('--check', generated, contract, *selection.reverse)
      assert status.success?, stderr
    end
  end

  def test_swagger_request_and_error_response_refs_and_wire_parameters
    output, stderr, status = fixture(SWAGGER)
    assert status.success?, stderr
    assert_includes output, 'operation_id: Some("createWidget")'
    assert_includes output, 'path: "/v1/widgets"'
    assert_includes output, 'pub body: SchemaWidgetRequest'
    assert_includes output, 'pub filter: Option<Vec<i32>>'
    assert_includes output, 'Status201(String)'
    assert_includes output, 'Status409(String)'
    assert_includes output, 'json: json,'
  end

  def test_rejects_external_refs_and_cycles_without_emitting_partial_output
    {
      SWAGGER.sub('#/definitions/Widget~1Request', '../secret.yaml#/definitions/Widget') => 'expected same-document',
      SWAGGER.sub('enabled: { type: boolean }', "enabled: { '$ref': '#/definitions/Widget~1Request' }") => 'cyclic schema reference',
      SWAGGER.sub('enabled: { type: boolean }', 'enabled: { type: boolean, oneOf: [] }') => 'unsupported keys: oneOf',
      SWAGGER.sub('collectionFormat: multi', 'collectionFormat: csv') => 'collectionFormat: multi',
    }.each do |bad, expected|
      output, stderr, status = fixture(bad)
      refute status.success?
      assert_empty output
      assert_includes stderr, expected
    end
  end

  def test_rejects_an_operation_name_that_would_make_invalid_rust
    _, stderr, status = fixture(SWAGGER, 'type=POST /widgets')
    refute status.success?
    assert_includes stderr, 'reserved generated operation name'
  end

  def test_check_reports_stale_output_without_writing_it
    Dir.mktmpdir do |dir|
      path = File.join(dir, 'generated.rs')
      File.write(path, 'stale')
      output, stderr, status = fixture(SWAGGER, '--check', path)
      refute status.success?
      assert_empty output
      assert_includes stderr, 'generated Rust is stale'
      assert_equal 'stale', File.read(path)
    end
  end
end
