@testset "HMine Correctness On Toy Datasets" begin
    cases = [
        (name = "easy_three_items", minsup = 2),
        (name = "easy_single_frequent_item", minsup = 2),
        (name = "chapter2_example1", minsup = 3),
        (name = "chapter2_example2", minsup = 3),
        (name = "medium_input_normalization", minsup = 2),
        (name = "medium_chain_overlap", minsup = 3),
        (name = "hard_dense_four_items", minsup = 2),
    ]

    for case in cases
        dataset_path = joinpath(@__DIR__, "..", "data", "toy", "$(case.name).txt")
        expected_path = joinpath(@__DIR__, "..", "data", "toy", "output_$(case.name).txt")

        transactions = load_transactions(dataset_path)
        expected = load_spmf_reference(expected_path)

        @testset "$(case.name)" begin
            baseline = run_hmine(transactions, case.minsup)
            optimized = run_hmine_opt(transactions, case.minsup)

            @test pattern_map(baseline) == expected
            @test pattern_map(optimized) == expected
            @test pattern_map(baseline) == pattern_map(optimized)
        end
    end
end

@testset "HMine Edge Cases" begin
    empty_db = Vector{Vector{Int}}()

    @test isempty(run_hmine(empty_db, 1))
    @test isempty(run_hmine_opt(empty_db, 1))

    @test_throws ArgumentError run_hmine([[1, 2, 3]], 0)
    @test_throws ArgumentError run_hmine_opt([[1, 2, 3]], 0)
end
