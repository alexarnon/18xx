# frozen_string_literal: true

require 'lib/settings'
require 'view/game/actionable'
require 'view/game/titles/g_1892_ct/multi_bid_draft'

module View
  module Game
    module G1892CT
      class AuctionSlots < Snabberb::Component
        include Actionable
        include MultiBidDraft
        include Lib::Settings

        needs :step, default: nil

        def render
          props = { style: { display: 'flex', flexWrap: 'wrap', gap: '0.5rem', margin: '1rem 0' } }
          boxes = Array.new(@game.auction_slots) { |index| render_slot(@game.auction_items[index], index + 1) }

          h('div#auction_slots', props, boxes)
        end

        def render_slot(item, slot)
          title_props = {
            style: {
              padding: '0.4rem',
              backgroundColor: color_for(:bg2),
              color: color_for(:font2),
              fontStyle: 'italic',
            },
          }
          body_props = { style: { margin: '0.3rem 0.5rem 0.4rem' } }

          h('div.card', { style: { margin: '0', minWidth: '10rem' } }, [
            h('div.title', title_props, "Auction Item #{slot}"),
            h(:div, body_props, item ? render_item(item) : [h(:div, { style: { fontStyle: 'italic' } }, 'Empty')]),
          ])
        end

        def render_item(item)
          [
            h(:div, { style: { fontWeight: 'bold' } }, item_label(item)),
            *item_details(item).map { |line| h(:div, line) },
            render_ability(item),
            render_par_prices(item),
            render_bid_input(item),
          ].compact
        end

        def render_ability(item)
          return unless item.company?

          props = { style: { maxWidth: '16rem', marginTop: '0.3rem', fontSize: '80%' } }
          h(:div, props, item.target.desc)
        end

        def render_par_prices(item)
          return unless item.presidents_share?

          valid = @game.auction_par_prices(item.target, item.price)
          rows = @game.available_par_prices.sort_by { |share_price| -share_price.price }.map do |share_price|
            mark = valid.include?(share_price) ? ' ✓' : ''
            h(:div, "#{@game.format_currency(share_price.price)}#{mark}")
          end

          h(:div, { style: { marginTop: '0.3rem' } }, [h(:div, 'Par prices:'), *rows])
        end

        def render_bid_input(item)
          bidder = @step&.current_entity
          return if !bidder || !@step.can_bid_item?(bidder, item)

          multi = @step.bid_action == 'submit_bids'
          draft = multi ? draft_bids : {}
          pending = draft[item.target]
          max = @step.max_bid(bidder, item.target) - draft.values.sum(&:price) + (pending&.price || 0)
          return if max < @step.min_bid(item.target)

          input = h(:input, style: { width: '4rem', marginRight: '0.3rem' }, props: {
                      required: true,
                      value: pending&.price || @step.min_bid(item.target),
                      step: @step.min_increment,
                      min: @step.min_bid(item.target),
                      max: max,
                      type: 'number',
                    })
          bid = lambda do
            next if multi && !input.JS['elm'].JS.reportValidity

            action = create_bid(bidder, item, input)
            multi ? stage_bid(action) : process_action(action)
          end

          label = if pending
                    'Update Bid'
                  elsif multi
                    'Add Bid'
                  else
                    'Bid'
                  end
          h(:div, { style: { marginTop: '0.3rem' } }, [
            (h(:div, "Pending bid: #{@game.format_currency(pending.price)}") if pending),
            input,
            h(:button, { on: { click: bid } }, label),
          ].compact)
        end

        def create_bid(bidder, item, input)
          price = input.JS['elm'].JS['value'].to_i
          target = item.company? ? { company: item.target } : { corporation: item.target }
          Engine::Action::Bid.new(bidder, price: price, **target)
        end

        def item_label(item)
          return "#{item.target.name} (#{item.target.sym})" if item.company?
          return "#{item.target.name} President's Share" if item.presidents_share?

          "#{item.target.name} #{item.share.percent}% Share"
        end

        def item_details(item)
          lines = []
          if item.company?
            lines << "Face Value: #{@game.format_currency(item.target.value)}"
            lines << "Revenue: #{@game.format_currency(item.target.revenue)}"
          end
          lines << "Bid: #{@game.format_currency(item.price)}"
          lines << "Bidder: #{item.high_bidder.name}"
          lines << "Seller: #{item.seller.name}" if item.seller
          lines
        end
      end
    end
  end
end
