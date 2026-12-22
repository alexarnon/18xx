# frozen_string_literal: true

module Engine
  module Game
    module G1892CT
      class ShortTermLoanSlot
        attr_reader :bidder, :price

        def bid!(player, price)
          @bidder = player
          @price = price
        end
      end
    end
  end
end
