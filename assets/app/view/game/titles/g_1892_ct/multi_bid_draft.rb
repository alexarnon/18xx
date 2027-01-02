# frozen_string_literal: true

module View
  module Game
    module G1892CT
      module MultiBidDraft
        def self.included(base)
          base.needs :auction_bid_draft, default: nil, store: true
        end

        def draft_bids
          return {} unless @auction_bid_draft&.dig(:turn) == bid_turn

          @auction_bid_draft[:bids]
        end

        def bid_turn
          [@game.round, @game.current_entity, @game.last_game_action_id]
        end

        def stage_bid(bid)
          target = bid.company || bid.corporation
          bids = draft_bids.merge(target => bid)
          @step.validate_bids!(bid.entity, bids.values)
          store(:auction_bid_draft, { turn: bid_turn, bids: bids }, skip: false)
        rescue Engine::GameError => e
          store(:flash_opts, e.message)
        end
      end
    end
  end
end
