# frozen_string_literal: true

require_relative '../base'
require_relative 'map'
require_relative 'meta'

module Engine
  module Game
    module G1892CT
      class Game < Game::Base
        include_meta(G1892CT::Meta)
        include Map

        MARKET = [].freeze
        CERT_LIMIT = { 2 => 24, 3 => 21, 4 => 18, 5 => 15 }.freeze
        STARTING_CASH = { 2 => 300, 3 => 200, 4 => 150, 5 => 120 }.freeze
        PHASES = [{ name: 'A', tiles: [:yellow] }].freeze
      end
    end
  end
end
