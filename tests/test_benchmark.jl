@testset "Benchmark Dataset Reproducibility" begin
    raw_path = joinpath(@__DIR__, "..", "data", "demo", "groceries.csv")
    excluded_path = joinpath(@__DIR__, "..", "data", "demo", "excluded_items.txt")
    processed_path = joinpath(
        @__DIR__,
        "..",
        "data",
        "demo",
        "groceries_transactions_filtered.txt",
    )
    mapping_path = joinpath(
        @__DIR__,
        "..",
        "data",
        "demo",
        "groceries_item_mapping_filtered.tsv",
    )

    encoded_transactions, item_to_id = prepare_groceries_dataset(
        raw_path;
        excluded_path = excluded_path,
    )

    @test length(encoded_transactions) == 9773
    @test length(item_to_id) == 168

    transactions = load_transactions(processed_path)
    mapping = load_item_mapping(mapping_path)

    @test length(transactions) == 9773
    @test length(mapping) == 168

    baseline = run_hmine(transactions, 100)
    optimized = run_hmine_opt(transactions, 100)
    rules = generate_rules(baseline, length(transactions), 0.30)

    @test length(baseline) == 264
    @test pattern_map(baseline) == pattern_map(optimized)
    @test length(rules) == 57
    @test !isempty(rules)

    top_rule = first(rules)
    @test pretty_items(top_rule.antecedent, mapping) == "beef"
    @test pretty_items(top_rule.consequent, mapping) == "root vegetables"
    @test top_rule.support_count == 171
    @test top_rule.lift ≈ 3.0212 atol = 1e-4

    summaries = evaluate_parameter_grid(transactions, mapping, [80, 100, 120], [0.25, 0.30, 0.35])
    @test length(summaries) == 9
    @test summaries[5].minsup == 100
    @test summaries[5].minconf ≈ 0.30 atol = 1e-8
    @test summaries[5].rule_count == 57
end
