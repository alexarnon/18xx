# frozen_string_literal: true

require 'view/game/titles/g_1892_ct/auction_slots'
require 'view/game/titles/g_1892_ct/bank_of_money_digest'
require 'view/game/round/stock'

module View
  module Game
    module G1892CT
      class StockRound < View::Game::Round::Stock
        def render_bank
          h(:div, [super, render_bom])
        end

        def render_corporations
          [h(AuctionSlots), *super, render_bom_digest]
        end

        def render_bom_digest
          bom = @game.bom
          input = render_input(bom)
          children = [h(BankOfMoneyDigest, corporation: bom)]
          children << input if input && @selected_corporation == bom
          h(:div, { style: { display: 'inline-block', verticalAlign: 'top' } }, children)
        end

        def render_bom
          h(:div, { style: { display: 'inline-block', verticalAlign: 'top', marginBottom: '1rem' } }, [
            h(Corporation, corporation: @game.bom, selectable: false),
          ])
        end
      end
    end
  end
end
