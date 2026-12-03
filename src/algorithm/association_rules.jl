pattern_key(items::Vector{Int}) = join(sort(items), ',')

function generate_rules(
    results::Vector{PatternResult},
    n_transactions::Int,
    minconf::Float64,
)::Vector{AssociationRule}
    support_lookup = Dict{String, Int}()
    for result in results
        support_lookup[pattern_key(result.items)] = result.support
    end

    rules = AssociationRule[]

    for result in results
        items = result.items
        n_items = length(items)
        n_items < 2 && continue

        max_mask = (1 << n_items) - 1
        for mask in 1:(max_mask - 1)
            antecedent = Int[]
            consequent = Int[]

            @inbounds for index in 1:n_items
                if ((mask >> (index - 1)) & 1) == 1
                    push!(antecedent, items[index])
                else
                    push!(consequent, items[index])
                end
            end

            antecedent_support = get(support_lookup, pattern_key(antecedent), 0)
            consequent_support = get(support_lookup, pattern_key(consequent), 0)

            antecedent_support == 0 && continue
            consequent_support == 0 && continue

            confidence = result.support / antecedent_support
            confidence + eps(Float64) < minconf && continue

            support = result.support / n_transactions
            lift = confidence / (consequent_support / n_transactions)

            push!(
                rules,
                AssociationRule(
                    antecedent,
                    consequent,
                    result.support,
                    support,
                    confidence,
                    lift,
                ),
            )
        end
    end

    sort!(
        rules,
        by = rule -> (
            -rule.lift,
            -rule.confidence,
            -rule.support,
            join(rule.antecedent, ','),
            join(rule.consequent, ','),
        ),
    )

    return rules
end

function evaluate_parameter_grid(
    transactions::Vector{Vector{Int}},
    mapping::Dict{Int, String},
    minsup_values::Vector{Int},
    minconf_values::Vector{Float64},
)::Vector{NamedTuple}
    summaries = NamedTuple[]

    for minsup in minsup_values
        results = run_hmine(transactions, minsup)

        for minconf in minconf_values
            rules = generate_rules(results, length(transactions), minconf)

            if isempty(rules)
                push!(
                    summaries,
                    (
                        minsup = minsup,
                        minconf = minconf,
                        frequent_itemsets = length(results),
                        rule_count = 0,
                        top_lift = 0.0,
                        top_confidence = 0.0,
                        top_support_count = 0,
                        top_antecedent = "",
                        top_consequent = "",
                    ),
                )
                continue
            end

            top_rule = first(rules)
            push!(
                summaries,
                (
                    minsup = minsup,
                    minconf = minconf,
                    frequent_itemsets = length(results),
                    rule_count = length(rules),
                    top_lift = round(top_rule.lift; digits = 6),
                    top_confidence = round(top_rule.confidence; digits = 6),
                    top_support_count = top_rule.support_count,
                    top_antecedent = pretty_items(top_rule.antecedent, mapping),
                    top_consequent = pretty_items(top_rule.consequent, mapping),
                ),
            )
        end
    end

    return summaries
end
