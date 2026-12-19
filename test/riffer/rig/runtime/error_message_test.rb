# frozen_string_literal: true

require 'test_helper'
require 'anthropic'
require 'openai'

describe Riffer::Rig::Runtime::ErrorMessage do
  def sdk_error(status_error_class, url, message)
    sdk_error_with_body(status_error_class, url, { error: { message: message } })
  end

  def sdk_error_with_body(status_error_class, url, body)
    status_error_class.for(url: URI(url), status: 400, headers: {}, body: body, request: nil, response: nil)
  end

  def openai_error_with_body(body)
    sdk_error_with_body(OpenAI::Errors::APIStatusError, 'https://api.openai.com/v1', body)
  end

  describe '.of' do
    it 'keeps the message alone for an error from neither SDK' do
      assert_equal 'boom', Riffer::Rig::Runtime::ErrorMessage.of(StandardError.new('boom'))
    end

    it 'keeps the message alone for a body that is not a hash' do
      error = openai_error_with_body('Bad Gateway')

      assert_equal error.message, Riffer::Rig::Runtime::ErrorMessage.of(error)
    end

    it 'keeps the message alone for a body whose error is not a hash' do
      error = openai_error_with_body({ error: 'bad request' })

      assert_equal error.message, Riffer::Rig::Runtime::ErrorMessage.of(error)
    end

    it 'keeps the message alone for a body error without a string message' do
      error = openai_error_with_body({ error: { code: 400 } })

      assert_equal error.message, Riffer::Rig::Runtime::ErrorMessage.of(error)
    end

    it 'keeps the message alone when it already carries the body message' do
      error = sdk_error(Anthropic::Errors::APIStatusError, 'https://api.anthropic.com/v1/messages', 'model not found')

      assert_equal error.message, Riffer::Rig::Runtime::ErrorMessage.of(error)
    end

    it 'adds the message from the response body' do
      error = sdk_error(OpenAI::Errors::APIStatusError, 'https://openrouter.ai/api', 'no/such-model is not valid')

      assert_equal 'status=400 url=https://openrouter.ai/api: no/such-model is not valid',
                   Riffer::Rig::Runtime::ErrorMessage.of(error)
    end
  end
end
