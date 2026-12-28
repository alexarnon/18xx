# frozen_string_literal: true

require_relative '../../../round/operating'

module Engine
  module Game
    module G1892CT
      module Round
        class Operating < Engine::Round::Operating
          def hold_next_entity
            @holding_next_entity = true
            yield
            @holding_next_entity = false
            force_next_entity! if @next_entity_held
          end

          def force_next_entity!
            return @next_entity_held = true if @holding_next_entity

            @next_entity_held = false
            super
          end
        end
      end
    end
  end
end
