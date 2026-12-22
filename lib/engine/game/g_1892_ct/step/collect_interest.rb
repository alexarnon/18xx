# frozen_string_literal: true

require_relative '../../../step/base'
require_relative '../../../step/emergency_money'

module Engine
  module Game
    module G1892CT
      module Step
        class CollectInterest < Engine::Step::Base
          include Engine::Step::EmergencyMoney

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
            actions << 'choose' if @game.can_take_emergency_loan?(entity)
            actions << 'bankrupt' if actions.empty?
            actions
          end

          def can_go_bankrupt?(player)
            !emergency_options?(player)
          end

          def needed_cash(_entity)
            @owed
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

          def choice_name
            'Emergency loan'
          end

          def choices
            { 'loan' => "Take a loan (#{@game.format_currency(@game.loan_value)})" }
          end

          def process_choose(action)
            player = action.entity
            raise GameError, "#{player.name} cannot take a loan" unless @game.can_take_emergency_loan?(player)

            @game.take_loans!(player, 1)
            collect_interest!
          end

          def process_sell_shares(action)
            super
            collect_interest!
          end

          def process_bankrupt(action)
            player = action.entity
            raise GameError, "#{player.name} can still sell shares or take a loan" unless can_go_bankrupt?(player)

            if short_term?
              @game.bankrupt_on_short_term_loans!(player)
            else
              @game.bankrupt_on_interest!(player, @owed)
            end
            @debts.shift
            reset_debt!
            collect_interest!
          end

          def sellable_bundle?(bundle)
            return super unless bundle.corporation == @game.bio

            @game.share_pool.fit_in_bank?(bundle)
          end

          def can_sell_any?(player)
            @game.corporations.any? do |corporation|
              @game.bundles_for_corporation(player, corporation).any? { |bundle| can_sell?(player, bundle) }
            end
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
            can_sell_any?(player) || @game.can_take_emergency_loan?(player)
          end
        end
      end
    end
  end
end
