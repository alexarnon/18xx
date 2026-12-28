# frozen_string_literal: true

module Engine
  module Game
    module G1892CT
      module Auctions
        def auction_slots
          self.class::AUCTION_SLOTS
        end

        def auction_slot_free?
          @auction_items.size < auction_slots
        end

        def auction_item_for(target)
          @auction_items.find { |item| item.target == target }
        end

        def auction_slot_number(item)
          @auction_items.index(item) + 1
        end

        def auction_bid_str(target)
          return unless (item = auction_item_for(target))

          "Bid: #{format_currency(item.price)} ##{auction_slot_number(item)} (#{item.high_bidder.name})"
        end

        def unowned_purchasable_companies(_entity)
          @companies.select { |company| company.owner == @bank }
        end

        def auctionable_company?(company)
          buyable_bank_owned_companies.include?(company) && !auction_item_for(company)
        end

        def auctionable_presidents_share?(corporation)
          !corporation.ipoed && corporation_available?(corporation) && !auction_item_for(corporation)
        end

        def auctionable_share?(corporation, bidder)
          corporation != bio && corporation.ipoed && !auction_item_for(corporation) && !!auction_share_seller(corporation, bidder)
        end

        def auction_share_seller(corporation, bidder)
          @players.find do |player|
            player != bidder && player.percent_of(corporation) > self.class::AUCTIONABLE_HOLDING_PERCENT
          end
        end

        def min_auction_bid(target)
          return round_up_to_bid_multiple(target.value) if target.company?
          return min_presidents_share_bid(target) unless target.ipoed

          round_up_to_bid_multiple(target.share_price.price * self.class::SHARE_AUCTION_MIN_PERCENT_OF_CMV / 100.0)
        end

        def min_presidents_share_bid(corporation)
          round_up_to_bid_multiple(available_par_prices.map(&:price).min * corporation.presidents_share.num_shares)
        end

        def bid_multiple
          self.class::BID_MULTIPLE
        end

        def validate_bid!(bidder, price, min, max: nil, bid_name: 'Bid')
          raise GameError, "#{bid_name} must be at least #{format_currency(min)}" if price < min
          raise GameError, "Bids must be multiples of #{format_currency(bid_multiple)}" unless (price % bid_multiple).zero?
          raise GameError, "#{bidder.name} cannot commit #{format_currency(price)}" if max && price > max
        end

        def round_up_to_bid_multiple(amount)
          (amount.to_f / bid_multiple).ceil * bid_multiple
        end

        def round_down_to_dividend_multiple(amount)
          multiple = self.class::DIVIDEND_MULTIPLE
          (amount.to_f / multiple).floor * multiple
        end

        def committed_cash(player)
          (@auction_items + @pending_presidents_shares).sum { |item| item.high_bidder == player ? item.price : 0 }
        end

        def show_committed_cash?
          active_step.is_a?(G1892CT::Step::BuySellParShares)
        end

        def available_cash(player)
          player.cash - committed_cash(player)
        end

        def place_auction_item!(bid)
          target = bid.company || bid.corporation
          item =
            if target.company? || !target.ipoed
              G1892CT::AuctionItem.new(target)
            else
              seller = auction_share_seller(target, bid.entity)
              share = seller.shares_of(target).reject(&:president).first
              G1892CT::AuctionItem.new(target, share: share, seller: seller)
            end
          item.add_bid(bid)
          @auction_items << item
          @log << "#{bid.entity.name} places #{item.name} in auction slot #{@auction_items.size} "\
                  "with an initial bid of #{format_currency(bid.price)}"
        end

        def start_auction_round!
          @auctioned_items = !@auction_items.empty?
        end

        def overbid_auction_item!(item, bid)
          outbid = item.high_bidder
          item.add_bid(bid)
          @log << "#{bid.entity.name} bids #{format_currency(bid.price)} on #{item.name} "\
                  "in auction slot #{auction_slot_number(item)}, outbidding #{outbid.name}"
        end

        def close_auctions!
          items = @auction_items
          @auction_items = []
          items.each { |item| close_auction!(item) }
        end

        def close_auction!(item)
          if item.company?
            sell_auctioned_company!(item)
          elsif item.presidents_share?
            @pending_presidents_shares << item
            @log << "#{item.high_bidder.name} wins #{item.name} for #{format_currency(item.price)}"
          else
            sell_auctioned_share!(item)
          end
        end

        def sell_auctioned_company!(item)
          company = item.target
          winner = item.high_bidder
          company.owner&.companies&.delete(company)
          company.owner = winner
          winner.companies << company
          winner.spend(item.price, @bank)
          @log << "#{winner.name} wins #{company.name} for #{format_currency(item.price)}"
          after_buy_company(winner, company, item.price)
        end

        def sell_auctioned_share!(item)
          winner = item.high_bidder
          share = item.seller.shares_of(item.target).find { |s| !s.president && s.percent == item.share.percent }
          @log << "#{winner.name} wins #{item.name} for #{format_currency(item.price)}"
          @share_pool.transfer_shares(share.to_bundle, winner, spender: winner, receiver: item.seller, price: item.price)
        end

        def sells_auctioned_share?(seller, bundle)
          corporation = bundle.corporation
          item = auction_item_for(corporation)
          return false if !item || item.seller != seller

          held = seller.shares_of(corporation).count { |share| !share.president }
          held - bundle.shares.count { |share| !share.president } < 1
        end

        def auction_par_prices(corporation, price)
          num_shares = corporation.presidents_share.num_shares
          available_par_prices.select { |share_price| share_price.price * num_shares <= price }
        end

        def start_corporation!(item, share_price)
          corporation = item.target
          winner = item.high_bidder
          @pending_presidents_shares.delete(item)
          par_corporation(corporation, share_price)
          corporation.ipoed = true
          @log << "#{winner.name} pars #{corporation.name} at #{format_currency(share_price.price)}"
          @share_pool.transfer_shares(corporation.presidents_share.to_bundle, winner,
                                      spender: winner, receiver: corporation, price: item.price)
          @log << "#{winner.name} becomes the president of #{corporation.name}; "\
                  "#{corporation.name} receives #{format_currency(item.price)}"
          float_corporation(corporation) if corporation.floated?
          reserve_shares!(corporation)
          after_par(corporation)
          return @log << "WWI: #{corporation.name} starts without an Investor Private" if wwi_phase?

          @pending_investor_corporation = corporation
        end
      end
    end
  end
end
