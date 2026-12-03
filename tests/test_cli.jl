@testset "CLI I/O Compatibility" begin
    root_dir = joinpath(@__DIR__, "..")
    main_path = joinpath(root_dir, "main.jl")
    input_path = joinpath(root_dir, "data", "toy", "hard_dense_four_items.txt")
    expected_path = joinpath(root_dir, "data", "toy", "output_hard_dense_four_items.txt")
    expected_text = read(expected_path, String)

    mktempdir() do temp_dir
        output_path = joinpath(temp_dir, "output.txt")
        command = `$(Base.julia_cmd()) --project=$(root_dir) $(main_path) $(input_path) $(output_path) 2`
        process = run(pipeline(command, stdout = devnull, stderr = devnull))

        @test process.exitcode == 0
        @test read(output_path, String) == expected_text
    end
end

@testset "CLI Usage Errors" begin
    root_dir = joinpath(@__DIR__, "..")
    main_path = joinpath(root_dir, "main.jl")

    missing_args = `$(Base.julia_cmd()) --project=$(root_dir) $(main_path)`
    invalid_minsup = `$(Base.julia_cmd()) --project=$(root_dir) $(main_path) data/toy/easy_three_items.txt out.txt abc`

    @test run(pipeline(ignorestatus(missing_args), stdout = devnull, stderr = devnull)).exitcode == 1
    @test run(pipeline(ignorestatus(invalid_minsup), stdout = devnull, stderr = devnull)).exitcode == 1
end
