# frozen_string_literal: true

module TestOrderExample
  extend self

  def total(prices)
    return 0 if prices.empty?

    prices.sum
  end
end
