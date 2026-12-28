# frozen_string_literal: true

module Engine
  module Game
    module G1892CT
      module ShortTermLoans
        def short_term_loan_slots
          @short_term_loan_slots ||= []
        end

        def short_term_loan_value
          self.class::SHORT_TERM_LOAN_VALUE
        end

        def short_term_loan_slot_count
          @short_term_loan_slot_count ||= self.class::SHORT_TERM_LOAN_STARTING_SLOTS
        end

        def short_term_loan_max_slots
          self.class::SHORT_TERM_LOAN_MAX_SLOTS
        end

        def short_term_loan_min_return
          short_term_loan_value + self.class::SHORT_TERM_LOAN_MIN_INTEREST[@phase.tiles.last]
        end

        def open_short_term_loan_slots!
          @short_term_loan_slots = Array.new(short_term_loan_slot_count) { G1892CT::ShortTermLoanSlot.new }
          @log << "#{short_term_loan_count_text(short_term_loan_slot_count)} offered in this Loan Round"
        end

        def short_term_loan_count_text(count)
          "#{count} Short-Term Loan#{'s' unless count == 1}"
        end

        def update_short_term_loan_slot_count!(taken)
          old_count = short_term_loan_slot_count
          @short_term_loan_slot_count -= taken
          @log << "#{short_term_loan_count_text(taken)} taken: Short-Term Loans offered #{old_count} - #{taken} = "\
                  "#{@short_term_loan_slot_count}"
        end

        def refill_short_term_loan_slots!
          return if short_term_loan_slot_count >= short_term_loan_max_slots

          @short_term_loan_slot_count += 1
          @log << "Short-Term Loans offered rise by 1 to #{@short_term_loan_slot_count} "\
                  "(max #{short_term_loan_max_slots}) for the next Game Round"
        end

        def min_short_term_loan_bid(slot)
          slot.price ? slot.price + bid_multiple : short_term_loan_min_return
        end

        def bid_short_term_loan!(player, slot, price)
          index = short_term_loan_slots.index(slot)
          @log << "#{player.name} bids #{format_currency(price)} on Short-Term Loan #{index + 1}"
          slot.bid!(player, price)
        end

        def award_short_term_loans!
          won = short_term_loan_slots.select(&:bidder).group_by(&:bidder)
          @players.each do |player|
            slots = won[player]
            next unless slots

            amount = slots.size * short_term_loan_value
            total = slots.sum(&:price)
            @bank.spend(amount, player)
            player.short_term_loans += slots.size
            player.short_term_return += total
            @log << "#{player.name} wins #{slots.size} Short-Term Loan#{'s' unless slots.size == 1}, receives "\
                    "#{format_currency(amount)} and will return #{format_currency(total)} in the next Bank Round"
          end
          update_short_term_loan_slot_count!(short_term_loan_slots.count(&:bidder))
          @short_term_loan_slots = []
        end

        def short_term_loans_taken
          @players.sum(&:short_term_loans)
        end

        def short_term_loan_principal(player)
          player.short_term_loans * short_term_loan_value
        end

        def short_term_loan_interest(player)
          player.short_term_return - short_term_loan_principal(player)
        end

        def short_term_loan_description(player)
          count = player.short_term_loans
          "#{count} Short-Term Loan#{'s' unless count == 1}: #{format_currency(short_term_loan_principal(player))} + "\
            "#{format_currency(short_term_loan_interest(player))} interest"
        end

        def repay_short_term_loans!(player)
          principal = short_term_loan_principal(player)
          interest = short_term_loan_interest(player)
          player.spend(principal, @bank)
          player.spend(interest, bio)
          @log << "#{player.name} repays #{format_currency(principal)} to #{@bank.name} and pays "\
                  "#{format_currency(interest)} interest to the #{bio.name} for Short-Term Loans"
          clear_short_term_loans!(player)
        end

        def clear_short_term_loans!(player)
          player.short_term_loans = 0
          player.short_term_return = 0
        end
      end
    end
  end
end
