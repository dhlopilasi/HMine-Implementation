# HMine Implementation — Frequent Itemset Mining

Môn học: CSC14004 - Khai thác dữ liệu và ứng dụng
Thuật toán lựa chọn: HMine

## Quick Start

Khởi tạo môi trường:

```bash
julia --project=. -e "using Pkg; Pkg.instantiate()"
```

Chạy toàn bộ unit test:

```bash
julia --project=. tests/runtests.jl
```

Chạy HMine bằng command line:

```bash
julia --project=. main.jl data/toy/easy_three_items.txt output.txt 2
```

Chạy benchmark:

```bash
julia --project=. src/run_experiments.jl
```

Chạy riêng từng phần benchmark:

```bash
julia --project=. src/run_experiments.jl A
julia --project=. src/run_experiments.jl B
julia --project=. src/run_experiments.jl C
julia --project=. src/run_experiments.jl D
julia --project=. src/run_experiments.jl E
julia --project=. src/run_experiments.jl F
```

## Cấu trúc repo

```text
HMine-Implementation/
|-- README.md                    # Hướng dẫn chạy, kiểm thử, benchmark và đối chiếu yêu cầu
|-- Project.toml                 # Khai báo package Julia và compat Julia >= 1.9
|-- Manifest.toml                # Khóa phiên bản môi trường để tái lập
|-- main.jl                      # CLI: input.txt output.txt minsup
|-- src/
|   |-- Group_2.jl               # Entry point package, include source và export API
|   |-- structures.jl            # ItemTidset, PatternResult, HLink, HStructMem, AssociationRule
|   |-- utils.jl                 # Đọc/ghi SPMF, xử lý Groceries, lưu mapping/rules
|   |-- run_experiments.jl       # Script benchmark A-F cho Chương 4
|   |-- peak_memory_worker.jl    # Worker đo peak RSS trong process riêng
|   |__ algorithm/
|       |-- hmine.jl             # HMine cơ sở
|       |-- hmine_optimized.jl   # HMine tối ưu
|       |__ association_rules.jl # Sinh luật kết hợp
|-- tests/
|   |-- runtests.jl              # Entry chạy toàn bộ test
|   |-- test_helpers.jl          # Hàm đọc output tham chiếu và so sánh pattern
|   |-- test_correctness.jl      # Correctness trên 7 toy datasets
|   |-- test_benchmark.jl        # Reproducibility pipeline Groceries/demo
|   |__ test_cli.jl              # Kiểm tra CLI và I/O
|-- data/
|   |-- toy/                     # CSDL nhỏ và output tham chiếu cho Chương 2/test
|   |-- benchmark/               # Chess, Mushroom, Retail, Accidents + output SPMF
|   |__ demo/                    # Groceries và mapping cho ứng dụng
|-- notebooks/
|   |-- benchmark.ipynb          # Vẽ hình benchmark từ CSV và ghi nhận xét
|   |__ demo.ipynb               # Demo Groceries và association rules
|-- results/
|   |-- csv/                     # Kết quả thô của benchmark A-F
|   |-- correctness.png          # Hình correctness
|   |-- runtime_vs_minsup.png    # Hình runtime theo minsup
|   |-- itemcount_vs_minsup.png  # Hình số itemset theo minsup
|   |-- memory.png               # Hình average peak RSS
|   |-- scalability.png          # Hình scalability Retail
|   |-- txn_length_effect.png    # Hình ảnh hưởng độ dài giao dịch
|   |__ demo_top10_rules.tsv     # Top-10 luật kết hợp từ demo Groceries
```

## Môi trường & dependencies

Môi trường bắt buộc để chạy code chính:

- Julia `1.9` trở lên, được khai báo trong `Project.toml`.
- `Random`: đặt seed cố định và sinh dữ liệu tổng hợp.
- `Test`: chạy bộ unit test tự động.

```toml
[compat]
julia = "1.9"

[deps]
Random = "9a3f8284-a2c9-5f02-9a11-845980a1fd5c"
```

Môi trường tùy chọn:

- Python/Jupyter: chỉ cần khi mở hoặc render lại `notebooks/benchmark.ipynb` và `notebooks/demo.ipynb`.
- Java: chỉ cần khi muốn chạy lại runtime SPMF ở benchmark mục `B`.
- `spmf.jar`: không bắt buộc để chạy thuật toán của nhóm; chỉ dùng để đo lại thời gian tham chiếu của SPMF.

Repo không dùng bất kỳ thư viện Frequent Itemset Mining có sẵn nào. Các hàm khai thác frequent itemset, tối ưu HMine và sinh luật kết hợp đều nằm trong `src/`.

## Cài đặt HMine

### HMine cơ bản

File:

```text
src/algorithm/hmine.jl
```

API:

```julia
run_hmine(transactions, minsup)
```

Quy trình chính:

1. Quét database để xây tidset/support cho từng item.
2. Lọc frequent 1-itemset theo `minsup`.
3. Sắp xếp item theo thứ tự khai thác cố định.
4. Xây H-struct trong bộ nhớ bằng `HLink(tid, pos)`.
5. Đệ quy mở rộng prefix bằng projected database.
6. Trả về `Vector{PatternResult}` gồm itemset và support.

### HMine có tối ưu

File:

```text
src/algorithm/hmine_optimized.jl
```

API:

```julia
run_hmine_opt(transactions, minsup)
```

Các tối ưu chính:

- Tỉa nhánh và lọc candidate sớm theo `minsup`.
- Nén item id về miền liên tục `1..m`.
- Dùng bucket array để gom projected links.
- Dùng `Int32` cho `tid` và `pos` trong `HLink`.
- Dùng `sizehint!` để giảm cấp phát trung gian.

## I/O theo chuẩn SPMF & CLI

Input transaction:

```text
1 2 3
1 3
2 3 4
```

Output frequent itemset:

```text
1 2 3 #SUP: 4
```

Chạy bằng command line:

```bash
julia --project=. main.jl input.txt output.txt minsup
```

Ví dụ:

```bash
julia --project=. main.jl data/toy/easy_three_items.txt output.txt 2
```

CLI xử lý các lỗi cơ bản: thiếu tham số, input không tồn tại, `minsup` không parse được, hoặc `minsup <= 0`.

## Kiểm thử tự động

Lệnh chạy:

```bash
julia --project=. tests/runtests.jl
```

Output lần chạy gần nhất:

| Test set | Pass | Total | Time |
|---|---:|---:|---:|
| HMine Correctness On Toy Datasets | 21 | 21 | 0,9s |
| HMine Edge Cases | 4 | 4 | 0,0s |
| Benchmark Dataset Reproducibility | 16 | 16 | 0,4s |
| CLI I/O Compatibility | 2 | 2 | 0,8s |
| CLI Usage Errors | 2 | 2 | 1,4s |

Toy datasets được sử dụng:

- `easy_three_items`: CSDL nhỏ, dễ kiểm tra thủ công, có frequent itemset bậc 1-3.
- `easy_single_frequent_item`: trường hợp chỉ có một item đạt `minsup`, dùng để kiểm tra lọc item không phổ biến.
- `chapter2_example1`: ví dụ tay cơ sở trong Chương 2, dùng để bảo đảm code khớp phần minh họa report.
- `chapter2_example2`: ví dụ tay tình huống đặc biệt trong Chương 2.
- `medium_input_normalization`: dữ liệu có item trùng trong transaction và dòng comment, dùng để kiểm tra bước đọc/chuẩn hóa input.
- `medium_chain_overlap`: các giao dịch có overlap dạng chuỗi, kiểm tra khả năng sinh itemset nhiều mức.
- `hard_dense_four_items`: CSDL dày hơn, sinh nhiều tổ hợp frequent hơn để kiểm tra nhánh đệ quy.

Với mỗi toy dataset, test so sánh từng itemset và support với file `data/toy/output_*.txt`.

## Benchmark

Chạy toàn bộ:

```bash
julia --project=. src/run_experiments.jl
```

Chạy từng phần:

```bash
julia --project=. src/run_experiments.jl A
julia --project=. src/run_experiments.jl B
julia --project=. src/run_experiments.jl C
julia --project=. src/run_experiments.jl D
julia --project=. src/run_experiments.jl E
julia --project=. src/run_experiments.jl F
```

Tất cả kết quả thô được lưu ở `results/csv/`, hình biểu đồ được lưu ở `results/`

Benchmark datasets:

```text
Chess, Mushroom, Retail, Accidents
```

### A. Correctness với SPMF

| Dataset | HMine itemsets | SPMF itemsets | Match |
|---|---:|---:|---:|
| Chess | 8.227 | 8.227 | 100,0% |
| Mushroom | 600.817 | 600.817 | 100,0% |
| Retail | 159 | 159 | 100,0% |
| Accidents | 32.528 | 32.528 | 100,0% |

### B. Runtime theo `minsup`

Bảng dưới đây là runtime trung bình trên 7 mức `minsup` của mỗi dataset. Chi tiết từng mức nằm trong `results/csv/runtime_vs_minsup.csv`.

| Dataset | Baseline avg (ms) | Optimized avg (ms) | SPMF avg (ms) | Avg speedup Opt/Base |
|---|---:|---:|---:|---:|
| Chess | 633,212 | 353,913 | 30,571 | 1,789x |
| Mushroom | 13.756,145 | 9.997,036 | 43,429 | 1,376x |
| Retail | 180,354 | 163,828 | 103,286 | 1,101x |
| Accidents | 46.434,032 | 22.810,990 | 522,857 | 2,036x |

### C. Số lượng frequent itemset theo `minsup`

| Dataset | Minsup cao | Itemsets | Minsup thấp | Itemsets |
|---|---:|---:|---:|---:|
| Chess | 3037 | 77 | 2078 | 111.239 |
| Mushroom | 2525 | 2.587 | 253 | 12.372.681 |
| Retail | 882 | 159 | 23 | 47.448 |
| Accidents | 272146 | 149 | 136074 | 32.528 |

### D. Peak memory

Memory được đo bằng peak RSS trong process riêng. Repo lưu hai file: `memory_by_minsup.csv` cho từng mức `minsup`, và `memory.csv` cho trung bình theo dataset.

| Dataset | Minsup values | Baseline avg RSS | Optimized avg RSS | Thay đổi Opt/Base |
|---|---|---:|---:|---:|
| Chess | `3037, 2557, 2078` | 338,2 MB | 345,5 MB | +2,14% |
| Mushroom | `2525, 842, 253` | 1438,9 MB | 1478,1 MB | +2,73% |
| Retail | `882, 177, 23` | 366,1 MB | 361,3 MB | -1,30% |
| Accidents | `272146, 187100, 136074` | 1567,3 MB | 1530,5 MB | -2,35% |

### E. Scalability trên Retail

| Tỉ lệ dữ liệu | Số giao dịch | Minsup | Baseline (ms) | Optimized (ms) |
|---:|---:|---:|---:|---:|
| 10% | 8.816 | 88 | 4,388 | 3,734 |
| 25% | 22.040 | 220 | 10,913 | 9,164 |
| 50% | 44.081 | 441 | 21,325 | 17,592 |
| 75% | 66.122 | 661 | 31,172 | 26,091 |
| 100% | 88.162 | 882 | 42,299 | 34,965 |

### F. Ảnh hưởng độ dài giao dịch trung bình

Dữ liệu tổng hợp có 5.000 transaction, 200 item và `minsup = 250`.

| AvgLen | Baseline (ms) | Optimized (ms) | Itemsets |
|---:|---:|---:|---:|
| 5 | 0,269 | 0,316 | 0 |
| 10 | 2,425 | 1,776 | 75 |
| 15 | 11,712 | 4,632 | 200 |
| 20 | 17,161 | 6,880 | 200 |
| 25 | 22,883 | 8,332 | 200 |
| 30 | 29,183 | 9,888 | 200 |
| 35 | 37,253 | 13,201 | 200 |

## SPMF

SPMF chỉ dùng để tham chiếu. Repo đã lưu sẵn output SPMF:

```text
data/benchmark/output_chess.txt
data/benchmark/output_mushroom.txt
data/benchmark/output_retail.txt
data/benchmark/output_accidents.txt
```

Nếu chạy lại runtime SPMF ở mục `B`, cần đặt `spmf.jar` (tải tại trang chủ SPMF) tại root project hoặc truyền biến môi trường:

```bash
SPMF_JAR=/duong_dan/spmf.jar julia --project=. src/run_experiments.jl B
```

Nếu không có `spmf.jar`, script vẫn chạy nhưng cột `time_ms_spmf` sẽ là `NaN`.

## Demo ứng dụng

Phần ứng dụng dùng dữ liệu Groceries trong `data/demo/` để minh họa phân tích giỏ hàng. Pipeline gồm bốn bước:

1. Đọc file Groceries gốc và loại các item không cần xét bằng `excluded_items.txt`.
2. Mã hóa item dạng chuỗi thành item id số nguyên để đưa vào HMine.
3. Khai thác frequent itemset bằng `run_hmine`.
4. Sinh association rules và lưu top-k luật theo lift.

Ví dụ API:

```julia
using Group_2

# 1. Đọc và mã hóa dữ liệu Groceries
transactions, item_to_id = prepare_groceries_dataset(
    "data/demo/groceries.csv";
    excluded_path = "data/demo/excluded_items.txt",
)

# 2. Tạo mapping ngược để in tên item trong luật kết hợp
mapping = Dict(value => key for (key, value) in item_to_id)

# 3. Khai thác frequent itemset bằng chính hàm cài đặt HMine của nhóm
results = run_hmine(transactions, 100)

# 4. Sinh luật với minconf = 0.30 và lưu top-10 theo lift
rules = generate_rules(results, length(transactions), 0.30)
save_rules(rules, "results/demo_top10_rules.tsv", mapping, 10)
```

Ý nghĩa các hàm:

- `prepare_groceries_dataset`: đọc dữ liệu, lọc item bị loại, xây `item_to_id` và trả về transaction dạng số nguyên.
- `run_hmine`: khai thác frequent itemset từ transaction đã mã hóa.
- `generate_rules`: sinh luật kết hợp từ frequent itemset với điều kiện confidence tối thiểu.
- `save_rules`: lưu top-k luật ra file TSV, gồm item id, tên item, support, confidence và lift.

Phần này dùng chính output của HMine để sinh luật kết hợp, không dùng thư viện FIM bên ngoài.

## Reproducibility notes

- Dùng `Manifest.toml` để tái lập môi trường Julia.
- Benchmark dùng seed cố định: `Random.seed!(42)`.
