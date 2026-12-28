# frozen_string_literal: true

module G1892CTSpecHelpers
  def player(name)
    game.players.find { |p| p.name == name }
  end

  def messages
    game.log.map(&:message)
  end

  def messages_since(prefix)
    all = messages
    start = all.rindex { |message| message.start_with?(prefix) }
    all[start..]
  end

  def available_syms
    game.buyable_bank_owned_companies.map(&:sym)
  end

  def round_name
    game.round.class.name.split('::').last
  end

  def pass_bidding
    pass_turn while game.round.active_step.is_a?(Engine::Game::G1892CT::Step::AuctionBid)
  end

  def advance_to_phase(name)
    game.phase.next! until game.phase.name == name
  end

  def process!(action)
    game.process_action(action)
    raise game.exception if game.exception
  end

  def pass_turn
    process!(Engine::Action::Pass.new(game.current_entity))
  end

  def pass_all
    game.players.size.times { pass_turn }
  end

  def pass_until_round(klass)
    pass_turn until game.round.is_a?(klass)
  end

  def choose(choice)
    process!(Engine::Action::Choose.new(game.current_entity, choice: choice.is_a?(Hash) ? choice : choice.to_s))
  end

  def place_company(sym, price: nil)
    company = game.company_by_id(sym)
    process!(Engine::Action::Bid.new(game.current_entity, company: company, price: price || company.value))
    company
  end

  def start_in_stock_round(corporation, par: 67, investor_shares: 0)
    share_price = game.stock_market.par_prices.find { |price| price.price == par }
    price = game.round_up_to_bid_multiple(par * 2)
    process!(Engine::Action::Bid.new(game.current_entity, corporation: corporation, price: price))
    game.close_auctions!
    game.start_corporation!(game.pending_presidents_shares.first, share_price)
    game.start_investor!(corporation, investor_shares)
  end

  def take_loans_until_stock_round(counts)
    until game.round.is_a?(Engine::Round::Stock)
      count = counts.delete(game.current_entity.name)
      count ? choose(count) : pass_turn
    end
  end

  def take_loans_in_first_loan_round(counts)
    pass_all
    place_company('ATCo')
    pass_until_round(Engine::Game::G1892CT::Round::Loan)
    take_loans_until_stock_round(counts)
  end

  def set_cash(holder, amount)
    holder.spend(holder.cash - amount, game.bank) if holder.cash > amount
    game.bank.spend(amount - holder.cash, holder) if holder.cash < amount
  end

  def give_company(company, holder)
    company.owner.companies.delete(company) if company.owner.respond_to?(:companies)
    company.owner = holder
    holder.companies << company
    company
  end

  def build(tile_name, hex_id, rotation = 0)
    tile = game.tiles.find { |t| t.name == tile_name }
    action = Engine::Action::LayTile.new(builder, tile: tile, hex: game.hex_by_id(hex_id), rotation: rotation)
    game.instance_variable_set(:@loading, true)
    Engine::Game::G1892CT::Step::Track.new(game, game.round).lay_tile(action)
  ensure
    game.instance_variable_set(:@loading, false)
  end

  def stop(hex_id)
    tile = game.hex_by_id(hex_id).tile
    (tile.cities + tile.towns + tile.offboards).first
  end
end
