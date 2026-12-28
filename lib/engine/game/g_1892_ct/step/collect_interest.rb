# frozen_string_literal: true

require_relative '../../../step/base'
require_relative '../../../step/emergency_money'
require_relative 'emergency_loan'
require_relative 'sellable_shares'

module Engine
  module Game
    module G1892CT
      module Step
        class CollectInterest < Engine::Step::Base
          include Engine::Step::EmergencyMoney
          include EmergencyLoan
          include SellableShares

          def setup
            players = @round.entities
            @debts = players.reject { |player| player.loans.empty? }.map { |player| [player, :interest] } +
                     players.select { |player| player.short_term_return.positive? }.map { |player| [player, :short_term] }
            @owed = nil
            @waiting = false
          end

          def description
            'Pay Interest'
          end

          def round_state
            { interest_collected: false }
          end

          def active_entities
            @waiting ? [current_debtor] : []
          end

          def actions(entity)
            return [] if !@waiting || entity != current_debtor

            actions = []
            actions << 'sell_shares' if can_sell_any?(entity)
            actions << 'choose' if can_take_emergency_loan?(entity)
            actions << 'bankrupt' if actions.empty?
            actions
          end

          def can_go_bankrupt?(player)
            !emergency_options?(player)
          end

          def needed_cash(_entity)
            amount_owed
          end

          def available_cash(entity)
            entity.cash
          end

          def amount_owed
            @owed
          end

          def debt_name
            short_term? ? 'for Short-Term Loans' : 'interest'
          end

          def player_status(player)
            owes = "#{player.name} owes #{@game.format_currency(amount_owed)} #{debt_name} and has "\
                   "#{@game.format_currency(player.cash)}"
            return "#{owes}, but cannot sell shares or take loans to pay it." if actions(player).include?('bankrupt')

            "#{owes}, and must sell shares or take loans to pay it."
          end

          def process_choose(action)
            super
            collect_interest!
          end

          def loan_borrower(player)
            player
          end

          def can_take_emergency_loan?(player)
            @game.can_take_emergency_loan?(player)
          end

          def process_sell_shares(action)
            super
            collect_interest!
          end

          def process_bankrupt(action)
            player = action.entity
            raise GameError, "#{player.name} can still sell shares or take a loan" unless can_go_bankrupt?(player)

            @game.eliminate_player!(player, open_term_interest: short_term? ? 0 : @owed)
            @debts.shift
            reset_debt!
            collect_interest!
          end

          def sellable_bundle?(bundle)
            return super unless bundle.corporation == @game.bio

            @game.share_pool.fit_in_bank?(bundle)
          end

          def collect_interest!
            until @debts.empty?
              player = current_debtor
              next @debts.shift if player.bankrupt

              @owed ||= start_collection(player)
              @waiting = player.cash < @owed
              return if @waiting

              short_term? ? @game.repay_short_term_loans!(player) : @game.pay_interest!(player, @owed)
              @debts.shift
              reset_debt!
            end

            @round.interest_collected = true
            @game.pay_bio_dividend!
            pass!
          end

          private

          def current_debtor
            @debts.first&.first
          end

          def short_term?
            @debts.first&.last == :short_term
          end

          def reset_debt!
            @owed = nil
            @waiting = false
          end

          def start_collection(player)
            owed = short_term? ? player.short_term_return : @game.player_interest_owed(player)
            details = short_term? ? @game.short_term_loan_description(player) : @game.interest_description(player)
            @log << "#{player.name} owes #{@game.format_currency(owed)} #{debt_name} (#{details})"
            if player.cash < owed
              @log << "#{player.name} must raise #{@game.format_currency(owed - player.cash)} "\
                      'by selling shares or taking loans'
            end
            owed
          end

          def emergency_options?(player)
            can_sell_any?(player) || can_take_emergency_loan?(player)
          end
        end
      end
    end
  end
end
