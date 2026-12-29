# frozen_string_literal: true

module Engine
  module Game
    module G1892CT
      module Elimination
        def eliminated_players
          @eliminated_players ||= []
        end

        def remaining_players
          @players.reject(&:bankrupt)
        end

        def bankruptcy_limit_reached?
          remaining_players.size <= 1
        end

        def elimination_end_reason
          remaining_players.empty? ? :all_players_eliminated : :last_player_standing
        end

        def elimination_scores
          @elimination_scores ||= {}
        end

        def elimination_score_step
          self.class::ELIMINATION_SCORE_STEP
        end

        def eliminate_player!(player, open_term_interest: player_interest_owed(player), resigned: false)
          short_term_interest = short_term_loan_interest(player)
          resignation_requests.delete(player)
          @log << "-- #{player.name} #{resigned ? 'resigns' : 'is bankrupt'} and is eliminated from the game --"
          @corporations.select { |corporation| corporation != bio && corporation.owner == player }
                       .each { |corporation| nationalize!(corporation, player) }
          liquidate_eliminated_player!(player)
          settle_eliminated_player_debts!(player, open_term_interest, short_term_interest)
          declare_bankrupt(player)
          eliminated_players << player
          elimination_scores[player] = -(remaining_players.size + 1) * elimination_score_step
          resigned_players << player if resigned
        end

        def nationalize!(corporation, player)
          price = corporation.share_price.price
          @log << "#{corporation.name} is nationalized at #{format_currency(price)} per share"
          corporation.player_share_holders.each_key do |holder|
            next if holder == player

            pay_nationalized_holder!(holder, holder.num_shares_of(corporation), price, corporation.name)
          end
          nationalize_investor!(corporation, player, price)
          remove_destination_icons!(corporation)
          remove_nationalized_trains!(corporation)
          close_corporation(corporation)
          remove_depot_trains! if nationalization_removes_trains?
        end

        def remove_nationalized_trains!(corporation)
          return if corporation.trains.empty?

          @log << "#{corporation.name}'s trains leave play: #{corporation.trains.map(&:name).join(', ')}"
          corporation.trains.dup.each { |train| rust(train) }
        end

        def remove_depot_trains!
          removable_train_ranks.drop(self.class::TRAIN_REMOVAL_SKIPPED_RANKS)
                               .select { |rank| rank.size > 1 }
                               .first(self.class::TRAIN_REMOVAL_COUNT)
                               .each { |rank| remove_depot_train!(rank) }
        end

        def removable_train_ranks
          @depot.upcoming.reject { |train| train_removal_exempt?(train) }.group_by(&:name).values
        end

        def train_removal_exempt?(train)
          train.name == self.class::PERMANENT_TRAIN || train.name == self.class::PHASES.last[:on]
        end

        def remove_depot_train!(rank)
          train = rank.last
          @depot.remove_train(train)
          @log << "A #{train.name} train is removed from the depot (#{rank.size - 1} left)"
        end

        def nationalize_investor!(corporation, player, price)
          company = investor_company(corporation)
          return if !company || company.closed?

          owner = company.owner
          if owner && owner != @bank && owner != player
            pay_nationalized_holder!(owner, company.num_shares_of(corporation), price, company.name)
          end
          company.close!
          @log << "#{company.name} closes"
        end

        def pay_nationalized_holder!(holder, num_shares, price, source)
          amount = num_shares * price
          return unless amount.positive?

          @bank.spend(amount, holder)
          @log << "#{holder.name} receives #{format_currency(amount)} for #{share_count_text(num_shares)} of #{source}"
        end

        def share_count_text(num_shares)
          "#{num_shares} share#{'s' unless num_shares == 1}"
        end

        def remove_destination_icons!(corporation)
          name = destination_icon_name(corporation)
          destinations(corporation).each do |hex_id|
            hex_by_id(hex_id).tile.icons.reject! { |icon| icon.name == name }
          end
        end

        def liquidate_eliminated_player!(player)
          player.shares_by_corporation.each do |corporation, shares|
            next if shares.empty? || corporation.closed?

            sell_eliminated_shares!(player, corporation, shares.dup)
          end
          player.companies.dup.each { |company| liquidate_eliminated_company!(player, company) }
        end

        def sell_eliminated_shares!(player, corporation, shares)
          bundle = ShareBundle.new(shares)
          amount = bundle.num_shares * corporation.share_price.price
          @share_pool.transfer_shares(bundle, @share_pool, allow_president_change: false)
          @bank.spend(amount, player) if amount.positive?
          @log << "#{player.name}'s #{share_count_text(bundle.num_shares)} of #{corporation.name} go to the Bank Pool "\
                  "for #{format_currency(amount)}"
        end

        def kept_on_elimination?(company)
          investor?(company) || company.meta[:kept_on_elimination]
        end

        def liquidate_eliminated_company!(player, company)
          unless kept_on_elimination?(company)
            company.close!
            return @log << "#{company.name} closes"
          end

          amount = elimination_company_value(company)
          player.companies.delete(company)
          company.owner = @bank
          @bank.spend(amount, player) if amount.positive?
          @log << "#{company.name} goes to #{@bank.name} for #{format_currency(amount)}"
        end

        def elimination_company_value(company)
          return company.value unless investor?(company)

          corporation = investor_corporation(company)
          return 0 unless corporation.share_price

          company.num_shares_of(corporation) * corporation.share_price.price
        end

        def settle_eliminated_player_debts!(player, open_term_interest, short_term_interest)
          old_prime = prime_rate
          open_term_paid = pay_elimination_debt!(player, bio, open_term_interest, 'Open-Term interest')
          short_term_paid = pay_elimination_debt!(player, bio, short_term_interest, 'Short-Term interest')
          repay_eliminated_open_term_loans!(player)
          pay_elimination_debt!(player, @bank, short_term_loan_principal(player), 'Short-Term principal')
          clear_short_term_loans!(player)
          if player.cash.positive?
            @log << "#{player.name}'s remaining #{format_currency(player.cash)} goes to #{@bank.name}"
            player.spend(player.cash, @bank)
          end
          remove_pool_loans!([open_term_paid, short_term_paid].count(false))
          @log << "Prime rate #{rate_change(old_prime, prime_rate)}" if prime_rate != old_prime
        end

        def pay_elimination_debt!(player, creditor, owed, debt)
          return true unless owed.positive?

          paid = [player.cash, owed].min
          player.spend(paid, creditor) if paid.positive?
          @log << "#{player.name} pays #{format_currency(paid)} of #{format_currency(owed)} #{debt} to #{creditor_name(creditor)}"
          paid == owed
        end

        def creditor_name(creditor)
          creditor == bio ? "the #{bio.name}" : creditor.name
        end

        def repay_eliminated_open_term_loans!(player)
          return if player.loans.empty?

          total = player.loans.size
          repaid = player.loans.pop([total, (player.cash.to_f / loan_value).floor].min)
          amount = repaid.sum(&:amount)
          player.spend(amount, @bank) if amount.positive?
          @loan_pool.concat(repaid)
          player.loans.clear
          lost = total - repaid.size
          @log << "#{player.name} repays #{repaid.size} of #{total} Open-Term Loan#{'s' unless total == 1} for "\
                  "#{format_currency(amount)}; #{lost} #{lost == 1 ? 'is' : 'are'} lost"
        end

        def remove_pool_loans!(count)
          removed = @loan_pool.pop(count)
          return if removed.empty?

          @log << "The angry #{bio.name} removes #{removed.size} loan#{'s' unless removed.size == 1} from the pool"
        end

        def can_go_bankrupt?(player, corporation)
          step = @round.active_step
          return step.can_go_bankrupt?(player) if step.is_a?(G1892CT::Step::CollectInterest)

          super && !can_take_emergency_loan?(player)
        end
      end
    end
  end
end
