# Measured baseline

One full run of the harness, recorded so the numbers can be checked rather than
asserted. Treat it as a reference snapshot, not a target: latency depends on the
host and its load.

## Configuration

| | |
| --- | --- |
| Command | `dart run benchmark/jetleaf_data/benchmark.dart` |
| Dart SDK | 3.13.4 (stable) |
| Host | macOS 15.8.3, Intel Core i5-8279U @ 2.40 GHz, 16 GiB RAM |
| Protocol | 50 warmup calls, 200 samples, 200 µs target sample |

## Results

```
== metadata ==
benchmark                                         ops/sec        p50        p95        p99       mean   batch
metadata.construct_user                             9,716    29.4 µs     103 µs     306 µs     103 µs       8
metadata.construct_order_with_relationship         43,158    5.31 µs    18.8 µs     446 µs    23.2 µs      32
metadata.get_id_column                          2,314,229    0.21 µs    1.65 µs    3.93 µs    0.43 µs     256
metadata.get_insert_columns                       715,564    0.82 µs    3.41 µs    14.6 µs    1.40 µs      64
metadata.get_update_columns                       358,981    0.39 µs    1.21 µs    3.90 µs    2.79 µs     256
metadata.get_select_columns                     3,255,600    0.17 µs    0.43 µs    4.08 µs    0.31 µs    1024
metadata.column_by_property                     2,655,877    0.28 µs    0.89 µs    1.93 µs    0.38 µs     256
metadata.column_by_name                         1,685,430    0.51 µs    2.05 µs    2.76 µs    0.59 µs     128
metadata.relationship_by_property               1,842,273    0.19 µs    0.50 µs    3.61 µs    0.54 µs    1024
metadata.get_qualified_table_name               1,260,308    0.24 µs    1.44 µs    13.8 µs    0.79 µs     256
metadata.new_instance                              55,050    14.3 µs    39.4 µs    69.3 µs    18.2 µs      16
metadata.read_attribute                            81,051    6.48 µs    24.7 µs     109 µs    12.3 µs      32
metadata.write_attribute                          120,312    2.88 µs    5.32 µs    18.5 µs    8.31 µs      32
mapping.to_column                                  38,955    15.6 µs    74.9 µs     275 µs    25.7 µs       8
mapping.from_column                                38,726    9.75 µs    18.0 µs     105 µs    25.8 µs       8
mapping.from_column_value                         100,006    7.61 µs    17.5 µs    54.9 µs   10.00 µs      32
mapping.row_mapper                                  5,052    76.0 µs     282 µs    1.42 ms     198 µs       2
mapping.naming_snake_case                          14,563    17.1 µs    75.9 µs    1.24 ms    68.7 µs       8
mapping.naming_camel_case                       1,794,288    0.48 µs    0.93 µs    1.41 µs    0.56 µs     256

== repository ==
benchmark                                         ops/sec        p50        p95        p99       mean   batch
repository.save_insert                              2,421     201 µs     463 µs    1.40 ms     413 µs       1
repository.save_update                              2,788     157 µs     937 µs    5.47 ms     359 µs       2
repository.find_by_id                               1,913     203 µs    1.07 ms    7.59 ms     523 µs       2
repository.find_all_100                                70    8.11 ms   44.95 ms   63.63 ms   14.37 ms       1
repository.find_all_by_id_10                           69    7.42 ms   44.52 ms   62.50 ms   14.59 ms       1
repository.find_all_sorted                             67    8.64 ms   40.31 ms   52.69 ms   14.90 ms       1
repository.count                                   22,659    21.0 µs    71.1 µs     168 µs    44.1 µs       8
repository.exists_by_id                             1,635     123 µs     747 µs   16.17 ms     612 µs       2
repository.delete_by_id                             1,207     168 µs     690 µs   27.97 ms     828 µs       2
repository.delete_all_in_batch                        573     514 µs    2.71 ms   30.03 ms    1.75 ms       1
repository.find_page_20                               304    1.06 ms   16.82 ms   35.71 ms    3.29 ms       1
query.parse_complex                                 4,704    43.9 µs     337 µs    2.99 ms     213 µs       4
query.parse_simple                                 15,638    17.2 µs    57.4 µs     627 µs    63.9 µs       8
query.execute_list                                     64    7.44 ms   55.11 ms   70.76 ms   15.51 ms       1
query.execute_count                                17,470    43.0 µs     112 µs     314 µs    57.2 µs       1
query.execute_exists                                7,262     103 µs     223 µs     522 µs     138 µs       1
query.execute_delete                               25,039    30.0 µs    76.6 µs     159 µs    39.9 µs       2
paging.page_request                             1,138,682    0.18 µs    0.49 µs    1.47 µs    0.88 µs    1024
paging.sort_by                                  1,656,904    0.23 µs    0.82 µs    6.02 µs    0.60 µs     256
paging.page_from_content                           77,723    11.5 µs    15.1 µs    53.3 µs    12.9 µs       4

== sql ==
benchmark                                         ops/sec        p50        p95        p99       mean   batch
sql.sqlite.render_select_simple                    19,094    18.6 µs    49.4 µs     211 µs    52.4 µs      16
sql.sqlite.render_select_complex                   16,399    36.0 µs    84.8 µs     875 µs    61.0 µs       2
sql.sqlite.render_count                            83,994    4.74 µs    28.5 µs     128 µs    11.9 µs      64
sql.sqlite.render_delete                          223,854    3.92 µs    8.26 µs    9.26 µs    4.47 µs      64
sql.sqlite.build_insert                            30,831    8.08 µs    33.1 µs     975 µs    32.4 µs      32
sql.sqlite.build_update                            46,677    8.00 µs    31.6 µs     379 µs    21.4 µs      32
sql.sqlite.build_delete                           126,439    2.03 µs    7.97 µs     161 µs    7.91 µs     128
sql.sqlite.create_table                            21,372    13.3 µs    61.6 µs     799 µs    46.8 µs      16
sql.sqlite.create_table_with_indexes               37,790    7.75 µs    19.3 µs    92.8 µs    26.5 µs      16
sql.sqlite.create_index                            68,039    3.62 µs    10.4 µs     138 µs    14.7 µs      64
sql.sqlite.drop_table                             566,597    0.59 µs    1.92 µs    19.8 µs    1.76 µs     512
sql.sqlite.inspect_columns                        738,263    0.58 µs    2.51 µs    18.7 µs    1.35 µs     512
sql.sqlite.type_mapping                           564,225    0.65 µs    1.91 µs    25.6 µs    1.77 µs     256
sql.postgres.render_select_simple                  26,143    15.8 µs    53.9 µs     937 µs    38.3 µs      16
sql.postgres.render_select_complex                 14,825    30.8 µs     105 µs    1.27 ms    67.5 µs       8
sql.postgres.render_count                          93,457    4.31 µs    11.5 µs    75.3 µs    10.7 µs      64
sql.postgres.render_delete                        105,679    3.77 µs    19.4 µs     195 µs    9.46 µs      64
sql.postgres.build_insert                          41,462    8.02 µs    36.3 µs     446 µs    24.1 µs      32
sql.postgres.build_update                          48,319    8.22 µs    20.2 µs     161 µs    20.7 µs      32
sql.postgres.build_delete                         242,404    2.08 µs    5.30 µs    32.8 µs    4.13 µs     128
sql.postgres.create_table                          25,339    12.8 µs    28.7 µs     895 µs    39.5 µs      16
sql.postgres.create_table_with_indexes             41,147    6.67 µs    24.3 µs     420 µs    24.3 µs      32
sql.postgres.create_index                         236,215    3.48 µs    7.22 µs    24.0 µs    4.23 µs      32
sql.postgres.drop_table                           757,083    0.57 µs    1.68 µs    16.5 µs    1.32 µs     512
sql.postgres.inspect_columns                      517,130    0.50 µs    0.75 µs    35.2 µs    1.93 µs       4
sql.postgres.type_mapping                         418,555    0.88 µs    4.77 µs    41.2 µs    2.39 µs     512
sql.mysql.render_select_simple                     29,936    14.2 µs    32.8 µs     333 µs    33.4 µs      16
sql.mysql.render_select_complex                    17,558    29.4 µs    68.3 µs     293 µs    57.0 µs       8
sql.mysql.render_count                             75,882    4.30 µs    30.8 µs     212 µs    13.2 µs      64
sql.mysql.render_delete                            83,811    3.74 µs    19.1 µs     273 µs    11.9 µs      64
sql.mysql.build_insert                             49,762    7.09 µs    18.1 µs     194 µs    20.1 µs      32
sql.mysql.build_update                             63,027    7.92 µs    21.1 µs    68.1 µs    15.9 µs      32
sql.mysql.build_delete                            204,898    1.92 µs    6.39 µs    34.2 µs    4.88 µs     128
sql.mysql.create_table                             51,261    14.6 µs    34.1 µs     142 µs    19.5 µs       8
sql.mysql.create_table_with_indexes                45,621    7.28 µs    35.6 µs     408 µs    21.9 µs      32
sql.mysql.create_index                             81,559    2.99 µs    5.88 µs     154 µs    12.3 µs      64
sql.mysql.drop_table                              681,005    0.63 µs    2.83 µs    23.2 µs    1.47 µs     512
sql.mysql.inspect_columns                         744,002    0.69 µs    5.23 µs    16.6 µs    1.34 µs     512
sql.mysql.type_mapping                            672,445    0.92 µs    1.98 µs    7.87 µs    1.49 µs     256

== mongo ==
benchmark                                         ops/sec        p50        p95        p99       mean   batch
mongo.criteria.eq                               1,672,711    0.44 µs    0.99 µs    3.17 µs    0.60 µs     512
mongo.criteria.operators                          189,557    3.89 µs    10.3 µs    32.4 µs    5.28 µs      32
mongo.criteria.patterns                            28,561    6.53 µs    16.5 µs     515 µs    35.0 µs      16
mongo.criteria.composition                         19,158    21.6 µs    82.2 µs    1.29 ms    52.2 µs       8
mongo.criteria.build                              121,836    3.56 µs    13.9 µs    49.4 µs    8.21 µs      64
mongo.update.field_operators                       65,275    4.19 µs    20.6 µs     324 µs    15.3 µs      16
mongo.update.array_operators                       26,137    4.50 µs    21.4 µs    1.86 ms    38.3 µs      16
mongo.update.build                                 96,887    2.55 µs    19.2 µs     252 µs    10.3 µs     128
mongo.aggregation.match                            63,847    5.51 µs    16.1 µs     362 µs    15.7 µs      64
mongo.aggregation.pipeline                         22,371    14.8 µs    48.5 µs     299 µs    44.7 µs       8
mongo.aggregation.build                           101,352    3.20 µs    7.64 µs    43.6 µs    9.87 µs      64
mongo.dialect.filter_document                      17,057    31.1 µs     101 µs     671 µs    58.6 µs       8
mongo.dialect.sort_document                       242,813    0.97 µs    4.03 µs    51.8 µs    4.12 µs     256
mongo.dialect.insert_document                     699,454    0.60 µs    2.09 µs    19.9 µs    1.43 µs     512
mongo.dialect.update_document                     661,499    0.86 µs    1.63 µs    4.38 µs    1.51 µs     256
mongo.dialect.id_filter                           716,615    0.47 µs    0.98 µs    6.90 µs    1.40 µs     512
mongo.dialect.render_query                          4,161    56.9 µs     548 µs    4.22 ms     240 µs       4

== collection ==
benchmark                                         ops/sec        p50        p95        p99       mean   batch
collection.attach_loaded_100                        1,687     146 µs     379 µs   11.70 ms     593 µs       2
collection.diff_books_added                           835     451 µs    2.10 ms   22.37 ms    1.20 ms       1
collection.diff_books_removed                         863     459 µs    2.67 ms   17.60 ms    1.16 ms       1
collection.diff_many_to_many_added                    769     452 µs    2.66 ms   19.51 ms    1.30 ms       1
collection.diff_element_collection_added              911     453 µs    2.65 ms   18.09 ms    1.10 ms       1
collection.process_books                              415     912 µs    7.27 ms   29.52 ms    2.41 ms       1
collection.process_many_to_many                       689     674 µs    3.64 ms   17.75 ms    1.45 ms       1
collection.process_element_collection                 480     482 µs    5.72 ms   39.62 ms    2.08 ms       1
collection.flush_books                                858     347 µs    1.48 ms   15.66 ms    1.17 ms       1
collection.flush_many_to_many                         654     467 µs    4.64 ms   23.56 ms    1.53 ms       1
collection.flush_element_collection                 1,544     221 µs     509 µs   13.24 ms     648 µs       1

== schema ==
benchmark                                         ops/sec        p50        p95        p99       mean   batch
schema.snapshot_from_entities_3                    27,682    12.3 µs    27.6 µs    1.03 ms    36.1 µs      16
schema.snapshot_from_entities_50                    1,146     289 µs    1.49 ms   20.98 ms     872 µs       1
schema.snapshot_to_json                            17,137    20.1 µs    73.7 µs     509 µs    58.4 µs       8
schema.snapshot_from_json                          12,092    35.8 µs    63.7 µs    2.07 ms    82.7 µs       8
schema.diff_identical                              17,296    21.3 µs    52.7 µs     298 µs    57.8 µs       8
schema.diff_create_all                            122,273    2.71 µs    16.8 µs     186 µs    8.18 µs     128
schema.diff_alter                                  52,138    17.0 µs    18.0 µs    32.1 µs    19.2 µs       1
schema.generator_postgres                          22,917    12.4 µs    61.0 µs     834 µs    43.6 µs      16
schema.generator_mysql                             53,873    11.4 µs    47.9 µs    94.1 µs    18.6 µs      16
schema.generator_sqlite                            82,423    11.0 µs    19.0 µs    34.0 µs    12.1 µs       2
schema.script_create_all_postgres                  16,956    33.0 µs    68.1 µs     333 µs    59.0 µs       4
schema.script_create_all_mysql                      9,999    32.3 µs     176 µs    1.58 ms     100 µs       8
schema.script_alter_postgres                       10,576    41.8 µs    96.6 µs    1.41 ms    94.6 µs       8
```
