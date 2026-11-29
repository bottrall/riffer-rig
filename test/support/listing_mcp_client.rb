# frozen_string_literal: true

class ListingMcpClient
  attr_reader :listed #: Array[[String, String, Hash[String, String]]]

  # @rbs error: StandardError?
  # @rbs return: void
  def initialize(error = nil)
    @error = error
    @listed = []
  end

  # @rbs name: String
  # @rbs url: String
  # @rbs headers: Hash[String, String]
  # @rbs return: Array[singleton(Riffer::Tool)]
  def tools(name:, url:, headers:)
    @listed << [name, url, headers]
    raise @error if @error

    tool_name = "#{name}__ping"
    [Class.new(Riffer::Tool) do
      identifier tool_name
      description 'Pings the server.'
    end]
  end
end
