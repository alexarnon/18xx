# frozen_string_literal: true

require_relative '../../company'
require_relative '../../share_holder'

module Engine
  module Game
    module G1892CT
      class Company < Engine::Company
        include Engine::ShareHolder

        MIN_PRICE = 1
        MAX_PRICE_PERCENT = 150

        def value
          shares.empty? ? super : shares.sum(&:price)
        end

        def min_price
          self.class::MIN_PRICE
        end

        def max_price(_buyer = nil)
          return value unless shares.empty?

          (value * self.class::MAX_PRICE_PERCENT / 100.0).floor
        end
      end
    end
  end
end
