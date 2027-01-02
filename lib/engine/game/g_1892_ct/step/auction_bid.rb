# frozen_string_literal: true

require_relative '../../../step/buy_sell_par_shares'
require_relative 'item_auction'

module Engine
  module Game
    module G1892CT
      module Step
        class AuctionBid < Engine::Step::BuySellParShares
          include ItemAuction

          def setup
            super
            setup_auction
            @consecutive_passes ||= 0
          end

          def description
            'Sell Shares, then Bid on Auction Items'
          end

          def pass_description
            'Pass (Bid)'
          end

          def active?
            !@game.auction_items.empty?
          end

          def actions(entity)
            return [] unless entity == current_entity

            actions = [bid_action]
            actions << 'sell_shares' if can_sell_any?(entity)
            actions << 'pass'
            actions
          end

          def bid_action
            'bid'
          end

          def auto_actions(_entity); end

          def can_sell?(entity, bundle)
            super && !@game.sells_auctioned_share?(entity, bundle)
          end

          def sellable_corporations(player)
            @game.corporations.select { |c| c.ipoed && !@game.sellable_bundles(player, c).empty? }
          end

          def track_action(action, corporation, player_action = true)
            @round.current_actions << action if player_action
            @round.players_history[action.entity.player][corporation] << action
          end

          def min_bid(target)
            @game.auction_item_for(target).price + @game.bid_multiple
          end

          def max_bid(player, _target)
            (@game.available_cash(player).to_f / @game.bid_multiple).floor * @game.bid_multiple
          end

          def can_bid_item?(player, item)
            item.high_bidder != player && item.seller != player && min_bid(item.target) <= max_bid(player, item.target)
          end

          def validate_overbid!(action)
            entity = action.entity
            target = action.company || action.corporation
            item = @game.auction_item_for(target)
            raise GameError, "#{target.name} is not in an auction slot" unless item
            raise GameError, "#{entity.name} already has the high bid on #{item.name}" if item.high_bidder == entity
            raise GameError, "#{entity.name} cannot bid on their own share" if item.seller == entity

            @game.validate_bid!(entity, action.price, min_bid(target), max: max_bid(entity, target))
            item
          end

          def process_bid(action)
            item = validate_overbid!(action)
            @game.overbid_auction_item!(item, action)
            finish_bidding_turn!
          end

          def finish_bidding_turn!
            @consecutive_passes = 0
            end_turn!
          end

          def log_pass(entity)
            @log << "#{entity.name} passes"
          end

          def process_pass(action)
            log_pass(action.entity)
            @consecutive_passes = @round.current_actions.empty? ? @consecutive_passes + 1 : 0
            if @consecutive_passes == @round.entities.size
              @game.close_auctions!
            else
              end_turn!
            end
          end

          def end_turn!
            @round.next_entity_index!
            setup
          end
        end
      end
    end
  end
end
