# frozen_string_literal: true

module Riffer::Rig::Mcp
  Server = Data.define(
    :declaration, #: Riffer::Rig::Mcp::Declaration
    :tools, #: Array[singleton(Riffer::Tool)]
    :process #: Riffer::Rig::Mcp::Stdio?
  )
end
