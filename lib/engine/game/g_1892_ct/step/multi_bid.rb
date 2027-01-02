# frozen_string_literal: true

require_relative 'auction_bid'
require_relative '../../../action/submit_bids'

module Engine
  module Game
    module G1892CT
      module Step
        class MultiBid < AuctionBid
          def bid_action
            'submit_bids'
          end

          def pass_controls_view
            'G1892CT::MultiBidControls'
          end

          def validate_bids!(entity, bids)
            raise GameError, 'Submit at least one bid' if bids.empty?

            items = bids.map do |bid|
              raise GameError, 'All bids must be from the current bidder' unless bid.entity == entity
              raise GameError, 'Select one auction target per bid' unless [bid.company, bid.corporation].compact.one?
              raise GameError, 'Bid must be a whole number' unless bid.price.is_a?(Integer)

              validate_overbid!(bid)
            end

            raise GameError, 'Submit only one bid per lot' unless items.uniq.size == items.size
            raise GameError, 'Total commitments exceed available cash' if bids.sum(&:price) > @game.available_cash(entity)

            items
          end

          def process_submit_bids(action)
            items = validate_bids!(action.entity, action.bids)
            items.zip(action.bids).each { |item, bid| @game.overbid_auction_item!(item, bid) }
            finish_bidding_turn!
          end
        end
      end
    end
  end
end
