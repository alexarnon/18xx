# frozen_string_literal: true

require_relative '../../../step/bankrupt'

module Engine
  module Game
    module G1892CT
      module Step
        class Bankrupt < Engine::Step::Bankrupt
          def process_bankrupt(action)
            corporation = action.entity
            player = corporation.owner
            raise GameError, "#{player.name} cannot go bankrupt" unless @game.can_go_bankrupt?(player, corporation)

            @round.hold_next_entity { @game.eliminate_player!(player) }
          end
        end
      end
    end
  end
end
