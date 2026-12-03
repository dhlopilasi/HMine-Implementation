using Group_2
using Statistics
using Printf
using Random

const DATASETS = [
    (
        name    = "Chess",
        path    = "data/benchmark/chess.txt",
        spmf    = "data/benchmark/output_chess.txt",
        minsups = [3037, 2877, 2717, 2557, 2397, 2238, 2078], # 95%-65%
        ref_sup = 2557,
    ),
    (
        name    = "Mushroom",
        path    = "data/benchmark/mushrooms.txt",
        spmf    = "data/benchmark/output_mushroom.txt",
        minsups = [2525, 1684, 1263, 842, 674, 421, 253], # 30%-3%
        ref_sup = 842,
    ),
    (
        name    = "Retail",
        path    = "data/benchmark/retail.txt",
        spmf    = "data/benchmark/output_retail.txt",
        minsups = [882, 441, 265, 177, 89, 45, 23], # 1%-0.025%
        ref_sup = 882,
    ),
    (
        name    = "Accidents",
        path    = "data/benchmark/accidents.txt",
        spmf    = "data/benchmark/output_accidents.txt",
        minsups = [272146, 238128, 204110, 187100, 170092, 153082, 136074], # 80%-40%
        ref_sup = 136074,
    ),
]

const N_RUNS = 5
const OUT_DIR = "results/csv"
const SPMF_JAR = get(ENV, "SPMF_JAR", "spmf.jar")
const ALL_SECTIONS = Set(["A", "B", "C", "D", "E", "F"])

mkpath(OUT_DIR)
Random.seed!(42)

function bench(f, n::Int = N_RUNS)
    f()
    GC.gc()

    times = Float64[]
    mems = Int[]
    for _ in 1:n
        GC.gc()
        before = Base.gc_bytes()
        elapsed = @elapsed f()
        push!(times, elapsed * 1000)
        push!(mems, max(0, Base.gc_bytes() - before))
    end

    return median(times), minimum(times), median(mems)
end

function resolve_requested_sections(args::Vector{String})::Set{String}
    isempty(args) && return copy(ALL_SECTIONS)

    requested = Set{String}()
    for raw in args
        section = uppercase(strip(raw))
        section in ALL_SECTIONS || throw(ArgumentError("Unknown benchmark section: $raw"))
        push!(requested, section)
    end

    return requested
end

function powershell_query_memory(pid::Integer)::Int
    cmd = `powershell -NoProfile -Command "(Get-Process -Id $pid -ErrorAction SilentlyContinue | Select-Object -ExpandProperty WorkingSet64)"`
    try
        stripped = strip(read(cmd, String))
        isempty(stripped) && return 0
        parsed = tryparse(Int, stripped)
        return parsed === nothing ? 0 : parsed
    catch
        return 0
    end
end

function proc_query_memory(pid::Integer)::Int
    status_path = "/proc/$pid/status"
    isfile(status_path) || return 0

    for line in eachline(status_path)
        startswith(line, "VmRSS:") || continue
        parts = split(strip(line))
        length(parts) >= 2 || return 0
        parsed = tryparse(Int, parts[2])
        return parsed === nothing ? 0 : parsed * 1024
    end

    return 0
end

function ps_query_memory(pid::Integer)::Int
    try
        stripped = strip(read(`ps -o rss= -p $pid`, String))
        isempty(stripped) && return 0
        parsed = tryparse(Int, stripped)
        return parsed === nothing ? 0 : parsed * 1024
    catch
        return 0
    end
end

function query_process_memory(pid::Integer)::Int
    if Sys.iswindows()
        return powershell_query_memory(pid)
    elseif Sys.islinux()
        return proc_query_memory(pid)
    elseif Sys.isapple()
        return ps_query_memory(pid)
    else
        return 0
    end
end

function wait_for_process_exit(pid::Integer)
    if Sys.iswindows()
        while powershell_query_memory(pid) > 0
            sleep(0.05)
        end
    else
        return nothing
    end
end

function launch_worker_windows(worker_path::String, algorithm::String, dataset_path::String, minsup::Int, status_path::String)::Int
    julia_exe = joinpath(Sys.BINDIR, Base.julia_exename())
    workdir = pwd()
    cmd = """
    \$p = Start-Process -FilePath '$julia_exe' -ArgumentList '--project=.', '$worker_path', '$algorithm', '$dataset_path', '$minsup', '$status_path' -WorkingDirectory '$workdir' -PassThru -WindowStyle Hidden
    \$p.Id
    """
    output = read(`powershell -NoProfile -Command $cmd`, String)
    parsed = tryparse(Int, strip(output))
    parsed === nothing && error("Could not launch peak-memory worker")
    return parsed
end

function measure_peak_memory(algorithm::String, dataset_path::String, minsup::Int)::Float64
    worker_path = joinpath(@__DIR__, "peak_memory_worker.jl")
    peak_bytes = 0
    status_path = tempname()

    if Sys.iswindows()
        pid = launch_worker_windows(worker_path, algorithm, dataset_path, minsup, status_path)
        while true
            current = query_process_memory(pid)
            peak_bytes = max(peak_bytes, current)
            current == 0 && break
            sleep(0.05)
        end
        wait_for_process_exit(pid)
    else
        cmd = `$(Base.julia_cmd()) --project=. $worker_path $algorithm $dataset_path $minsup $status_path`
        process = run(cmd; wait = false)
        while process_running(process)
            pid = try
                getpid(process)
            catch
                0
            end
            pid > 0 && (peak_bytes = max(peak_bytes, query_process_memory(pid)))
            sleep(0.05)
        end
        wait(process)
        process.exitcode == 0 || error("Peak-memory worker failed for $algorithm on $dataset_path")
    end

    status = isfile(status_path) ? strip(read(status_path, String)) : ""
    rm(status_path, force = true)
    startswith(status, "OK") || error("Peak-memory worker failed for $algorithm on $dataset_path")
    return peak_bytes / 1024.0
end

spmf_available() = isfile(SPMF_JAR)

spmf_output_sink() = Sys.iswindows() ? "NUL" : "/dev/null"

function spmf_minsup_percent(minsup_count::Int, n_transactions::Int)::String
    n_transactions > 0 || throw(ArgumentError("n_transactions phai lon hon 0"))

    # SPMF HMine receives minsup as a ratio/percentage and internally applies ceil.
    # Use the middle of the interval that maps back to minsup_count to avoid
    # floating-point roundoff raising the threshold by one transaction.
    ratio = (minsup_count - 0.5) / n_transactions
    return string(ratio * 100.0, "%")
end

function get_spmf_stats(dataset_path::String, minsup_count::Int, n_transactions::Int)::Tuple{Float64, Int}
    spmf_available() || return (NaN, -1)

    minsup_percent = spmf_minsup_percent(minsup_count, n_transactions)
    output_path = spmf_output_sink()
    cmd = `java -jar $SPMF_JAR run HMine $dataset_path $output_path $minsup_percent`
    try
        out = Pipe()
        run(pipeline(cmd, stdout = out, stderr = devnull))
        close(out.in)
        output_str = String(read(out))
        time_match = match(r"Total time ~ (\d+) ms", output_str)
        count_match = match(r"Frequent itemsets count\s*:\s*(\d+)", output_str)
        if time_match !== nothing
            runtime = parse(Float64, time_match.captures[1])
            count = count_match === nothing ? -1 : parse(Int, count_match.captures[1])
            return runtime, count
        end
    catch
        return (NaN, -1)
    end

    return (NaN, -1)
end

function load_spmf_output(path::String)
    result = Dict{Vector{Int}, Int}()
    open(path) do io
        for line in eachline(io)
            line = strip(line)
            isempty(line) && continue
            parts = split(line, "#SUP:")
            items = sort(parse.(Int, split(strip(parts[1]))))
            sup = parse(Int, strip(parts[2]))
            result[items] = sup
        end
    end
    return result
end

function match_rate(got::Vector{PatternResult}, expected::Dict)
    got_map = Dict(sort(result.items) => result.support for result in got)
    correct = count(entry -> get(got_map, entry[1], -1) == entry[2], expected)
    return isempty(expected) ? 100.0 : correct / length(expected) * 100
end

function run_correctness_section()
    open(joinpath(OUT_DIR, "correctness.csv"), "w") do io
        println(io, "dataset,our_count,spmf_count,match_rate_pct")

        for ds in DATASETS
            isfile(ds.path) || (@warn "Thiếu dataset: $(ds.path)"; continue)
            isfile(ds.spmf) || (@warn "Thiếu output tham chiếu SPMF: $(ds.spmf)"; continue)

            transactions = load_transactions(ds.path)
            results = run_hmine(transactions, ds.ref_sup)
            expected = load_spmf_output(ds.spmf)
            rate = match_rate(results, expected)

            @printf("  %-12s  our=%6d  spmf=%6d  match=%.2f%%\n",
                    ds.name, length(results), length(expected), rate)
            println(io, "$(ds.name),$(length(results)),$(length(expected)),$(round(rate, digits = 4))")

            if rate < 100.0
                got_map = Dict(sort(result.items) => result.support for result in results)
                mismatched = filter(entry -> get(got_map, entry[1], -1) != entry[2], expected)
                println("    -> CẢNH BÁO LỖI ở $(ds.name):")
                for (items, sup) in first(collect(mismatched), 3)
                    our_sup = get(got_map, items, "Không tìm thấy")
                    println("       Itemset: $items | SPMF báo: $sup | Code mình báo: $our_sup")
                end
            end
        end
    end
end

function run_runtime_section()
    if !spmf_available()
        @warn "Không tìm thấy SPMF jar tại $(abspath(SPMF_JAR)). Cột time_ms_spmf sẽ được ghi NaN."
    end

    open(joinpath(OUT_DIR, "runtime_vs_minsup.csv"), "w") do io
        println(io, "dataset,minsup,minsup_pct_spmf,time_ms_baseline,time_ms_optimized,time_ms_spmf,spmf_itemset_count")

        for ds in DATASETS
            isfile(ds.path) || continue
            transactions = load_transactions(ds.path)
            n_transactions = length(transactions)

            for sup in ds.minsups
                t_base, _, _ = bench(() -> run_hmine(transactions, sup))
                t_opt, _, _ = bench(() -> run_hmine_opt(transactions, sup))
                t_spmf, count_spmf = get_spmf_stats(ds.path, sup, n_transactions)

                pct = round(sup / n_transactions * 100, digits = 1)
                @printf("  %-12s  minsup=%6d (%5.1f%%)  base=%9.1fms  opt=%9.1fms  spmf=%7.1fms\n",
                        ds.name, sup, pct, t_base, t_opt, t_spmf)
                println(io, "$(ds.name),$(sup),$(spmf_minsup_percent(sup, n_transactions)),$(round(t_base, digits = 3)),$(round(t_opt, digits = 3)),$(round(t_spmf, digits = 3)),$(count_spmf)")
            end
        end
    end
end

function run_itemcount_section()
    open(joinpath(OUT_DIR, "itemcount_vs_minsup.csv"), "w") do io
        println(io, "dataset,minsup,itemset_count")

        for ds in DATASETS
            isfile(ds.path) || continue
            transactions = load_transactions(ds.path)

            for sup in ds.minsups
                results = run_hmine(transactions, sup)
                @printf("  %-12s  minsup=%6d  count=%8d\n", ds.name, sup, length(results))
                println(io, "$(ds.name),$(sup),$(length(results))")
            end
        end
    end
end

function select_memory_minsups(minsups)::Vector{Int}
    isempty(minsups) && return Int[]
    indexes = unique([1, cld(length(minsups), 2), length(minsups)])
    return [minsups[index] for index in indexes]
end

function run_memory_section()
    detail_path = joinpath(OUT_DIR, "memory_by_minsup.csv")
    summary_path = joinpath(OUT_DIR, "memory.csv")

    open(detail_path, "w") do detail_io
        println(detail_io, "dataset,minsup,peak_rss_baseline_kb,peak_rss_optimized_kb")

        open(summary_path, "w") do summary_io
            println(summary_io, "dataset,minsup_values,n_minsups,avg_peak_rss_baseline_kb,avg_peak_rss_optimized_kb")

            for ds in DATASETS
                isfile(ds.path) || continue
                selected_minsups = select_memory_minsups(ds.minsups)
                peak_bases = Float64[]
                peak_opts = Float64[]

                for sup in selected_minsups
                    peak_base = measure_peak_memory("baseline", ds.path, sup)
                    peak_opt = measure_peak_memory("optimized", ds.path, sup)
                    push!(peak_bases, peak_base)
                    push!(peak_opts, peak_opt)

                    @printf("  %-12s  minsup=%6d  base=%.1f KB  opt=%.1f KB\n",
                            ds.name, sup, peak_base, peak_opt)
                    println(detail_io, "$(ds.name),$(sup),$(round(peak_base, digits = 1)),$(round(peak_opt, digits = 1))")
                end

                avg_base = mean(peak_bases)
                avg_opt = mean(peak_opts)
                joined_minsups = join(selected_minsups, "|")

                @printf("  %-12s  avg over %-17s  base=%.1f KB  opt=%.1f KB\n",
                        ds.name, joined_minsups, avg_base, avg_opt)
                println(summary_io, "$(ds.name),$(joined_minsups),$(length(selected_minsups)),$(round(avg_base, digits = 1)),$(round(avg_opt, digits = 1))")
            end
        end
    end
end

function run_scalability_section()
    retail_path = "data/benchmark/retail.txt"
    isfile(retail_path) || return

    all_transactions = load_transactions(retail_path)
    percents = [0.10, 0.25, 0.50, 0.75, 1.00]

    open(joinpath(OUT_DIR, "scalability.csv"), "w") do io
        println(io, "pct,n_transactions,minsup,time_ms_baseline,time_ms_optimized")

        for pct in percents
            n_transactions = round(Int, pct * length(all_transactions))
            subset = all_transactions[1:n_transactions]
            minsup = max(1, round(Int, 0.01 * n_transactions))

            t_base, _, _ = bench(() -> run_hmine(subset, minsup))
            t_opt, _, _ = bench(() -> run_hmine_opt(subset, minsup))

            @printf("  %5.0f%%  n=%6d  minsup=%4d  base=%7.1fms  opt=%7.1fms\n",
                    pct * 100, n_transactions, minsup, t_base, t_opt)
            println(io, "$(round(pct * 100, digits = 1)),$(n_transactions),$(minsup),$(round(t_base, digits = 3)),$(round(t_opt, digits = 3))")
        end
    end
end

function gen_synthetic(n_transactions::Int, avg_len::Int, n_items::Int)
    result = Vector{Vector{Int}}()
    for _ in 1:n_transactions
        len = max(1, round(Int, avg_len + randn() * 2))
        items = sort(unique(rand(1:n_items, len)))
        push!(result, items)
    end
    return result
end

function run_txn_length_section()
    open(joinpath(OUT_DIR, "txn_length_effect.csv"), "w") do io
        println(io, "avg_len,time_ms_baseline,time_ms_optimized,itemset_count")

        for avg_len in [5, 10, 15, 20, 25, 30, 35]
            db = gen_synthetic(5000, avg_len, 200)
            minsup = 250

            t_base, _, _ = bench(() -> run_hmine(db, minsup))
            t_opt, _, _ = bench(() -> run_hmine_opt(db, minsup))
            count_patterns = length(run_hmine(db, minsup))

            @printf("  avg_len=%2d  base=%7.1fms  opt=%7.1fms  items=%6d\n",
                    avg_len, t_base, t_opt, count_patterns)
            println(io, "$(avg_len),$(round(t_base, digits = 3)),$(round(t_opt, digits = 3)),$(count_patterns)")
        end
    end
end

function main(args::Vector{String})
    requested = resolve_requested_sections(args)

    "A" in requested && run_correctness_section()
    "B" in requested && run_runtime_section()
    "C" in requested && run_itemcount_section()
    "D" in requested && run_memory_section()
    "E" in requested && run_scalability_section()
    "F" in requested && run_txn_length_section()

    println("CSV files đã lưu tại: $OUT_DIR/")
    for (section, file_name) in [
        ("A", "correctness.csv"),
        ("B", "runtime_vs_minsup.csv"),
        ("C", "itemcount_vs_minsup.csv"),
        ("D", "memory.csv"),
        ("D", "memory_by_minsup.csv"),
        ("E", "scalability.csv"),
        ("F", "txn_length_effect.csv"),
    ]
        section in requested && println("- $file_name")
    end
end

main(ARGS)
