# frozen_string_literal: true

require_relative '../../../step/special_track'

module Engine
  module Game
    module G1892CT
      module Step
        class PurchaseBuild < Engine::Step::SpecialTrack
          def actions(entity)
            entity == pending_purchase_build_company ? ACTIONS : []
          end

          def active_entities
            [pending_purchase_build_company].compact
          end

          def active?
            !!pending_purchase_build_company
          end

          def blocks?
            active?
          end

          def description
            "Lay Tile for #{pending_purchase_build_company.name}"
          end

          def abilities(entity, **kwargs, &block)
            return unless entity&.company?

            @game.abilities(entity, :tile_lay, time: 'purchase', **kwargs, &block)
          end

          def legal_tile_rotation?(entity_or_entities, hex, tile)
            super && @game.bridge_crosses_canal?(hex, tile)
          end

          def process_lay_tile(action)
            super
            @game.complete_purchase_build!(action.entity, action.hex)
          end

          private

          def pending_purchase_build_company
            @game.pending_purchase_build_company
          end
        end
      end
    end
  end
end
