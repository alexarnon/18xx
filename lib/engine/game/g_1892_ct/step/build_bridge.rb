# frozen_string_literal: true

require_relative '../../../step/special_track'

module Engine
  module Game
    module G1892CT
      module Step
        class BuildBridge < Engine::Step::SpecialTrack
          def actions(entity)
            entity == pending_bridge_company ? ACTIONS : []
          end

          def active_entities
            [pending_bridge_company].compact
          end

          def active?
            !!pending_bridge_company
          end

          def blocks?
            active?
          end

          def description
            "Build Bridge for #{pending_bridge_company.name}"
          end

          def abilities(entity, **kwargs, &block)
            return unless entity&.company?

            @game.abilities(entity, :tile_lay, time: 'bridge', **kwargs, &block)
          end

          def legal_tile_rotation?(entity_or_entities, hex, tile)
            super && @game.bridge_crosses_canal?(hex, tile)
          end

          def process_lay_tile(action)
            super
            @game.complete_bridge!(action.entity)
          end

          private

          def pending_bridge_company
            @game.pending_bridge_company
          end
        end
      end
    end
  end
end
