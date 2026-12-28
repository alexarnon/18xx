# frozen_string_literal: true

module Engine
  module Game
    module G1892CT
      module Step
        module SellableShares
          def can_sell_any?(player)
            @game.corporations.any? do |corporation|
              @game.bundles_for_corporation(player, corporation).any? { |bundle| can_sell?(player, bundle) }
            end
          end
        end
      end
    end
  end
end
