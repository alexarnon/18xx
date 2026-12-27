# frozen_string_literal: true

require 'lib/settings'
require 'view/game/actionable'

module View
  module Game
    module G1892CT
      class ShortTermLoanSlots < Snabberb::Component
        include Actionable
        include Lib::Settings

        needs :step

        def render
          props = { style: { display: 'flex', flexWrap: 'wrap', gap: '0.5rem', margin: '0.5rem 0 1rem' } }
          boxes = @game.short_term_loan_slots.map.with_index { |slot, index| render_slot(slot, index) }
          boxes = [h(:div, { style: { fontStyle: 'italic' } }, 'No Short-Term Loans offered in this Loan Round')] if boxes.empty?

          h('div#short_term_loan_slots', props, boxes)
        end

        def render_slot(slot, index)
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
            h('div.title', title_props, "Short-Term Loan #{index + 1}"),
            h(:div, body_props, [
              h(:div, "Loan: #{@game.format_currency(@game.short_term_loan_value)}"),
              *slot_details(slot),
              render_bid_input(slot, index),
            ].compact),
          ])
        end

        def slot_details(slot)
          return [h(:div, { style: { fontStyle: 'italic' } }, 'No bids')] unless slot.bidder

          [h(:div, "Return: #{@game.format_currency(slot.price)}"), h(:div, "Bidder: #{slot.bidder.name}")]
        end

        def render_bid_input(slot, index)
          bidder = @step.current_entity
          return if !bidder || !@step.can_bid_short_term_loan_slot?(bidder, slot)

          min = @game.min_short_term_loan_bid(slot)
          input = h(:input, style: { width: '4rem', marginRight: '0.3rem' }, props: {
                      value: min,
                      step: @game.bid_multiple,
                      min: min,
                      type: 'number',
                    })
          bid = -> { create_bid(bidder, index, input) }

          h(:div, { style: { marginTop: '0.3rem' } }, [input, h(:button, { on: { click: bid } }, 'Bid')])
        end

        def create_bid(bidder, index, input)
          price = input.JS['elm'].JS['value'].to_i
          process_action(Engine::Action::Choose.new(bidder, choice: { 'slot' => index, 'price' => price }))
        end
      end
    end
  end
end
