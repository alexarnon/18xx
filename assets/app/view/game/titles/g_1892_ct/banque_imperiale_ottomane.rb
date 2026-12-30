# frozen_string_literal: true

require 'view/game/corporation'

module View
  module Game
    module G1892CT
      class BanqueImperialeOttomane < Corporation
        NO_DIVIDEND_STR = '—'

        def render
          select_corporation = lambda do
            store(:selected_corporation, selected? ? nil : @corporation) if @selectable
          end

          card_style = { cursor: 'pointer', display: @display }
          if selected?
            card_style[:backgroundColor] = 'lightblue'
            card_style[:color] = 'black'
            card_style[:border] = '1px solid'
          end

          h('div.corp.card', { style: card_style, on: { click: select_corporation } }, card_children)
        end

        def card_children
          children = [render_title]
          children << render_notice if @game.banque_imperiale_ottomane_notice
          children << render_last_dividend
          children << render_projected_interest
          children.push(render_shares, render_loans)
        end

        def render_notice
          h(:div, bg2_row_props, @game.banque_imperiale_ottomane_notice)
        end

        def bg2_row_props
          {
            style: {
              textAlign: 'center',
              backgroundColor: color_for(:bg2),
              color: color_for(:font2),
            },
          }
        end

        def render_last_dividend
          props = bg2_row_props
          props[:style][:display] = 'block'
          h(:div, props, [
            'Last Run: ',
            h('span.bold', { attrs: { title: 'paid out' } }, last_dividend_str),
          ])
        end

        def render_projected_interest
          props = bg2_row_props
          props[:style][:display] = 'block'
          h(:div, props, [
            'Projected Run: ',
            h('span.bold', { attrs: { title: 'interest due now' } }, @game.format_currency(@game.bio_projected_interest)),
          ])
        end

        def last_dividend_str
          dividend = @game.bio_last_dividend
          dividend ? @game.format_currency(dividend) : self.class::NO_DIVIDEND_STR
        end

        def render_loans
          rows = render_loan_status_rows
          @game.prime_rate_changes.each do |prime_rate_change|
            change, count, rate = prime_rate_change
            rows << h(:tr, [
              h('td.left', "If #{count} more loan#{'s' unless count == 1} #{change}"),
              h('td.right', "#{rate}%"),
            ])
          end

          bucket_rows = @game.loan_table_rows.map do |bucket|
            rate, available, size = bucket
            h(:tr, [h('td.right', "#{rate}%"), h('td.right', "#{available} (#{size})")])
          end

          h(:div, [
            h('table.center', table_props, [h(:tbody, rows)]),
            h('table.center', table_props, [
              h(:thead, [h(:tr, [h(:th, 'Rate'), h(:th, 'Available (Size)')])]),
              h(:tbody, bucket_rows),
            ]),
            h('table.center', table_props, [
              h(:thead, [h(:tr, [h(:th, 'Player Loans'), h(:th, 'Margin')])]),
              h(:tbody, render_margin_rows),
            ]),
            h('table.center', table_props, [
              h(:thead, [h(:tr, [h(:th, 'Phase'), h(:th, 'Max Loans')])]),
              h(:tbody, render_phase_loan_limit_rows),
            ]),
          ])
        end

        def table_props
          { style: { borderCollapse: 'collapse', marginTop: '0.3rem' } }
        end

        def render_loan_status_rows
          open_term = "#{@game.bio_loans_taken}/#{@game.bio_loan_count}"
          rows = [h('tr.ipo', [h('td.left', 'Prime Rate'), h('td.right', "#{@game.prime_rate}%")])]
          rows << render_fixed_prime_rate_row if @game.fixed_prime_rate
          rows.push(
            h('tr.ipo', [h('td.left', 'Open-Term Loans'), h('td.right', open_term)]),
            h('tr.ipo', [h('td.left', 'Short-Term Loans'), h('td.right', @game.short_term_loans_taken.to_s)]),
          )
        end

        def render_fixed_prime_rate_row
          h('tr.ipo', { attrs: { title: "fixed for this #{@game.fixed_prime_period}" } }, [
            h('td.left', 'Fixed Prime Rate'),
            h('td.right', "#{@game.fixed_prime_rate}%"),
          ])
        end

        def render_phase_loan_limit_rows
          current_color = @game.phase.tiles.last
          @game.phase_loan_limits.map do |color, limit|
            render_phase_loan_limit_row(color, limit, color == current_color)
          end
        end

        def render_phase_loan_limit_row(color, limit, current)
          bg_color = color_for(color)
          name_props = { style: { backgroundColor: bg_color, color: contrast_on(bg_color) } }
          row_props = { style: { fontWeight: current ? 'bold' : 'normal' } }
          h(:tr, row_props, [h('td.left', name_props, color.to_s.capitalize), h('td.right', limit.to_s)])
        end

        def render_margin_rows
          @game.loan_margin_rows.map do |margin_row|
            min, max, margin = margin_row
            loans = if !max
                      "#{min}+"
                    elsif max == min
                      min.to_s
                    else
                      "#{min}–#{max}"
                    end
            h(:tr, [h('td.right', loans), h('td.right', "+#{margin}%")])
          end
        end
      end
    end
  end
end
