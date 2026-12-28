# frozen_string_literal: true

module Engine
  module Game
    module G1892CT
      module Step
        module ItemBidding
          def committed_cash(player, _show_hidden = false)
            @game.committed_cash(player)
          end

          def min_increment
            @game.bid_multiple
          end
        end
      end
    end
  end
end
