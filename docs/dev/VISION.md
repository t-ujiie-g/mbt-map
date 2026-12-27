# mbt-map Vision

mbt-map の設計の拠りどころ。いまも効いている目標・予算・原則・方針と、これからの計画だけを置く。Phase 0〜20 の計画と経過（各 Phase の範囲と完了条件、計測、予算を上げた経緯、ほかのライブラリとの機能の突き合わせ）は、前のリポジトリ `t-ujiie-g/mbmap` の VISION.md・PROGRESS.md と、このリポジトリの [PROGRESS.md](../../PROGRESS.md) にある。いまある仕組みの説明は [ARCHITECTURE.md](ARCHITECTURE.md) とその分冊にある。

## 1. ゴール

MoonBit で書いた、**サーバーに頼らない WebGIS の実行基盤**（フロントエンドで完結する GIS ライブラリ）。表示・データ加工・解析・3D がブラウザ内で完結し、**使う分しか読み込まない**。

| 柱 | 中身 | 位置づけ |
|---|---|---|
| 表示 | 2D のベクトルタイルとラスタ、ラベル、GeoJSON、地形、地球表示、3D（建物の押し出し、glTF、3D Tiles、I3S、点群） | 入口。軽く、速く。3D は表示モードの 1 つとして扱う |
| データ | 形式の読み書き（GeoJSON、CSV、Shapefile、FlatGeobuf、KML、GeoTIFF など）、GIS の Web サービスの読み込み、座標系変換 | 解析と表示をつなぐ土台 |
| 解析 | 空間索引、計測、空間関係、集計、ジオメトリ演算、ラスタ解析、経路探索 | Worker 上の Wasm で動かし、メインスレッドを塞がない |
| ヘッドレス UI | 地図の操作、検索、計測、凡例、レイヤー一覧、属性テーブル、作図・編集などを、**見た目を持たない API**（状態・操作・イベント）として渡す | 見た目は作り手が自由に作る。組み立て済みのウィジェットは作らない |

- 機能の網羅は目指さない。各柱で、ブラウザ内で完結させる価値が大きいものから作る。サーバー側の機能が欠かせないものは作らない（§5）。
- **特定の UI フレームワークに依存しない**。地図は「canvas を受け取って描く命令的なエンジン」とし、UI フレームワークとの統合は外側の薄い層で行う。
- 使い方の優先順位：
  1. **TS/JS から**（最優先）：npm パッケージ `mbt-map`。型定義（`.d.ts`）付きの ESM。
  2. **Web Component**（`<mbt-map>`）：どのフレームワークからも使える共通の受け口。
  3. **MoonBit から**：mooncakes の `t-ujiie-g/mbtmap`（npm の実装の上の型付きの API）と、rabbita 向けの `t-ujiie-g/mbtmap_rabbita`（§6）。
- 計算コアは純 MoonBit で書き、どのバックエンド（wasm / wasm-gc / js / native）でもテストが通ること。

## 2. 性能目標とサイズ予算（常に計測する）

| 指標 | 目標 |
|---|---|
| 1 タイルのデコード＋テッセレーション（z14 都市部） | bench fixtures の中央タイル 4.6ms 以下、35 タイルの中央値 11.7ms 以下 |
| フレーム時間 | 60fps、パン・ズーム中の GC 停止なし。代理指標：1 フレームの描画 CPU 時間 p95 が 1.44ms 以下、20ms 超のフレーム 0 |
| 初回描画まで | 215ms 未満 |

上の値は、同じハーネス・同じスタイルで測った基準（MapLibre GL JS 6.16.0。デコードはその 1/2、初回描画はそれより短く）から決めた。測定条件は `bench/` と前のリポジトリの PROGRESS.md にある。中級の Android 端末の実機計測は当面行わない。

サイズ（gzip）は入口ごとの予算で守る。**正は `npm/scripts/size.mjs`** で、CI が予算と入口の間の参照の制限を確かめ、超えたら失敗させる。主なもの：

| 入口 | 予算 |
|---|---|
| `mbt-map`（表示、メインスレッド側） | 172KB |
| 表示用 Worker（Wasm 含む） | 100KB |
| `mbt-map/element` | 5KB（`mbt-map` の上に） |
| `mbt-map/ui` | 全部入りで 14KB（Phase 21 のコントローラの分、2026-12-06 ユーザー判断）、コントローラ 1 つ 2KB |
| `mbt-map/search` | 5KB |
| `mbt-map/draw` | 10KB |
| `mbt-map/print` | 5KB。PDF の部分（最初の `toPDF` で読む `print-pdf.js`、ワーカー、Wasm）は 25KB（フォントの埋め込みとベクトル出力を含む。2026-12-21 ユーザー判断） |
| `mbt-map/services`、`mbt-map/table`、`mbt-map/analysis`、`mbt-map/data`、`mbt-map/geodesic`、`mbt-map/3d` | 12KB、9KB、6KB、2KB、2KB、10KB（それぞれの Worker と Wasm は別の行。table・analysis・data が共有するワーカー接続 `clients.js` は 2KB） |

- **表示しか使わない利用者のバンドルは、ほかの入口を足しても 1 バイトも増えない**こと。
- 新しい入口やモジュールは、作るときに測ってから予算を決め、`size.mjs` に行を足す。予算の変更はユーザーの判断で行い、PROGRESS.md に記録する。
- 数値はすべて `bench/` の再現できるスクリプトで出し、結果の JSON（`bench/results/`）から書く。体感や推測で「速い」と書かない。

## 3. アーキテクチャの原則

パッケージと入口の一覧、依存の向きの全体、タイルの流れは [ARCHITECTURE.md](ARCHITECTURE.md) にある。ここには、変えるならユーザーの確認が要る決まりだけを置く。

- **依存は一方向**：`core` から表示の `map`、その外の `npm`・`element` へ向かい、逆方向の依存を作らない。`map/` 以下のパッケージは、いかなる UI フレームワークにも依存しない。
- **メインスレッドはジオメトリを触らない**（§4-3）。デコード、スタイルの評価、テッセレーションは Worker の Wasm が行い、出力のバッファをそのまま GPU へ渡す。
- **入口の分割と遅延ロード**：npm パッケージは 1 つ（`mbt-map`）のまま、subpath exports で入口を分ける。`import` しない入口はバンドルに入らない。データ・解析・サービス・3D の Wasm は表示用 Worker とは別のモジュールにし、初めて使うときに読み込んで専用の Worker で動かす。API は Promise を返す。
- **Wasm は入口ごとに 1 つ**を基本にする。ある機能群の固有のコードが gzip で約 20KB を超えたら、別のモジュールに切り出す。表示用 Worker に解析を入れる一体型にはしない。
  - 根拠（計測）：wasm-gc のモジュールを増やす固定費はほぼ 0（空のモジュールで 0.18KB）だが、core の共通のコード（三角関数、整数の文字列化など）がモジュールごとに約 6KB 重複する。読み込みは 1〜2.5ms、Worker の起動は 2〜6ms で、一体型と実行速度は変わらない。
- **データの共通形式は列指向**：内部の受け渡しは、GeoArrow 互換の列指向レイアウト（座標・オフセット・属性を列ごとの型付き配列）を ArrayBuffer として持ち、transfer する。読み込み → 解析 → 表示がコピーなしでつながり、解析の結果はそのまま描画のソースになる。レイアウトは `geom/table.mbt` と [FORMATS.md](FORMATS.md) にある。
- `map/` とファサードは、データ・解析・サービス・3D の入口を import しない。それらは表示に依存せず、表示とは列指向のバッファだけでつながる。

## 4. 高性能化の設計原則

1. **ホットパスでアロケーションしない**。頂点・インデックスは事前に確保した `FixedArray`/`Bytes` に書き込む。Struct-of-Arrays を基本とする
2. **頂点は量子化**：タイル内座標を `TILE_EXTENT`（8192、MapLibre の `EXTENT` と同じ）に換算して Int16 で持つ。属性もできるだけ UInt8/Int16 に正規化する
3. **ゼロコピー転送**：Worker の出力はそのまま `ArrayBuffer` として transfer し、メインスレッドでは `bufferData` するだけ。メインスレッドでジオメトリを触らない。表示用 Worker は wasm-gc（wasm・wasm-gc・js を実測して決めた。[TOOLCHAIN.md](TOOLCHAIN.md)）
4. **描画コール削減**：タイル×レイヤー単位でバッファを結合し、VAO を使い回す。同じ形のレイヤーはバッファを共有する
5. **フレームループは差分駆動**：カメラ・データが変わらないフレームは描画しない
6. **遅延と予測**：表示範囲外の地物はデコードしない。ズーム遷移中は親/子タイルで穴埋めする
7. **Worker プール**：ハードウェアのスレッド数の半分、1〜4。リクエストに優先度を付け、見えなくなったタイルは取り消す
8. **使う分しか読み込まない**：機能は入口ごとに分け、Wasm も入口ごとに遅延ロードする。入口ごとのサイズ予算を CI で守る
9. **データは列指向のまま流す**：読み込み・解析・描画の間で、地物単位のオブジェクトを作らない。重い処理は Worker 上の Wasm で行う
10. **3D を見越したカメラと座標**：カメラは bearing・pitch・高さを持つ 4×4 行列で表し、描画はタイルや中心からの相対座標で行う（float32 の精度不足を避ける）

## 5. スコープ

いまある機能は [docs/](../README.md)（入口ごとのガイド、[style-support.md](../style-support.md)）と ARCHITECTURE.md にある。ここには、線を引いたものだけを置く。

### 後回し（需要を見て）
- GeoPackage（依存が重いので、入口を分けたうえで検討）。GeoParquet は §8「テーブルの段階」の T.6 へ移した
- WebGPU バックエンド、MapLibre Tile (MLT)
- ボクセル、ガウシアンスプラッティング、時間で動く 3D（CZML 相当）、COPC / LAZ の点群
- スタイルの部品化（imports・config・slots に当たるもの）、色の LUT
- rabbita 以外の UI ライブラリ向けの部品（§6）

### やらない（当面）
- Style Spec の完全互換、プラグイン機構、古いブラウザへの対応（WebGL2 と WebAssembly GC が要る）
- 組み立て済みの UI ウィジェット（見た目を持つ部品）。機能はヘッドレスな API で渡し、作り方は example で示す
- サーバー側の機能が欠かせないもの：タイル配信、データベース、認証（ポータル、OAuth）、編集結果の保存と同期、ジオコーディングやルート探索・到達圏のサービス、ジオエンリッチメント、画像サーバーの解析、ストリーミング。ライブラリはブラウザ内で完結させ、保存や共有は利用者のアプリに任せる
  - 外部のサービスにつなぐ部分は、**差し替えられる口**（GeoSearch のプロバイダ、`transformRequest` など）だけを用意する。特定のサービスを既定にしない
  - 標準の形式のタイルやデータ（XYZ、TileJSON、PMTiles、WMTS、OGC API）や、仕様が公開されている Web サービス（ArcGIS REST API、OGC の WMS・WFS など）を読むのは、データの読み込みとして扱う。どこから配るかは利用者が決める
  - 印刷はクライアントで完結させる（§8 の Phase 21）。サーバーで描き直さず、ブラウザで高解像度に描いて PDF にする
- ほかの GIS SDK の機能の網羅

## 6. API 方針

### スタイルの互換（方針 D、ユーザー判断）

- 既定では、未対応の式・値・プロパティがあっても地図を描く。そのプロパティは既定値に戻し、レイヤーそのものが描けないときだけ、そのレイヤーを外す。どれも警告（コンソールと、パス付きの一覧を持つイベント）で知らせる。
- `strict: true` を渡すと、未対応のあるスタイル全体を拒む。正確さを確かめたい作り手やテスト向け。
- 黙って無視するプロパティは作らない（必ず警告する）。
- 未対応のものは、MapLibre と同じに描けるよう可能なかぎり対応していく。いまの対応は [style-support.md](../style-support.md) にある。

### TS

MapLibre GL JS の API に**名前と形を寄せる**（移行しやすくするため）が、完全互換は目指さない。寄せた API は、同じ入力に同じ結果を返すことをゴールデン（`bench/`）で確かめる。

データ処理と解析は別の入口（`mbt-map/table`、`mbt-map/data`、`mbt-map/analysis` など）から使う。初回の呼び出しで Wasm を読み込み、Worker で実行して Promise を返す。結果は列指向の表で、`toGeoJSON()` で地図のソースになる。

### Web Component

- `<mbt-map style-url="..." center="139.76,35.68" zoom="12">` のように属性で初期化でき、プロパティで `map` インスタンスに触れる。属性は厳密に読み、不正な値は `mbt-map-error` で知らせて使わない。
- `mbt-map-move`、`mbt-map-load` などを `CustomEvent` で発火する。
- Shadow DOM の中に canvas を持つので、仮想 DOM 系のフレームワークからは「中身を触らない 1 要素」として扱える。これが UI フレームワークに依存しないことの要。

### MoonBit

- 中身（ファサード）は TS のまま、MoonBit には **npm の実装を中で使う型付きの API**（`moonbit/mbtmap`、js ターゲット）を出す。地図、カメラ、イベント、型付きのスタイルと式（MapLibre の style-spec から生成。JSON も渡せる）。ファサードを MoonBit に移す案は、メインのバンドルが大きくなるので取りやめた（PROGRESS.md）。MoonBit で書いた処理をメインのバンドルに入れるのは、描画のエンジンのように MoonBit で書く意味が大きいものに限る。
- カメラの状態は値として取得・設定でき、イベントは購読と解除ができる。
- UI ライブラリには、`<mbt-map>` を包む薄い部品で応える。いまあるのは rabbita 向けの `moonbit/mbtmap_rabbita`（要素を view に、イベントをメッセージに）。ほかのライブラリ向けは需要を見てから作り、**コアを特定の流儀に寄せない**。着手の前に、対象のライブラリの現行のソースで、外部の DOM とカスタム要素の扱いを確かめる。

### ヘッドレス UI

- 機能は**見た目を持たないコントローラ**として渡す。コントローラは、状態（値として取得できる）、操作（メソッド）、変化の通知（購読と解除）だけを持ち、DOM を作らない。描画が要るもの（作図中の線、計測の補助線、選択の強調）は、地図のレイヤーとして描く。
- 作り手は、状態を読んで好きな見た目（素の DOM、React、Vue、Svelte、Canvas など）で描き、ユーザーの操作をメソッドに渡す。キーボード操作や ARIA に要る状態（選択中の候補、展開中かどうかなど）もコントローラが持つ。
- コントローラは表示の入口（`mbt-map`）の公開 API だけを使い、内部に依存しない。表示だけを使う利用者のバンドルは増えない。コントローラごとに tree-shaking で落とせること。

- GeoSearch のプロバイダは `{ name, search(query, { signal, bbox, limit }), reverse?(lngLat) }` の形。既定は**サーバーに問い合わせない**もの（座標の読み取り、読み込んだデータの属性検索）。外部の検索 API は、同じ形のプロバイダとして作り手が足す（利用条件と出典表示は作り手の責任）。

## 7. 作業ルール

- **MoonBit の構文・ツールチェーンは変化が速い**。公式ドキュメント（docs.moonbitlang.com）、`moon ide doc`、生成される `.mbti` で確かめてから書く。記憶で API を推測しない。ツールチェーンの版は `scripts/toolchain.env` に固定する。
- `moon check`、`moon test`（全ターゲット）、`moon fmt`、`moon info` を通してからコミットする（AGENTS.md §1）。
- テストは**黄金データ**で：既存の実装の出力と突き合わせるスクリプトを `bench/` に置く。テッセレーションは、三角形の総面積が元のポリゴンと一致することも確かめる。
- テストデータは少数を、出典表記とともに fixtures にする（`NOTICE-dev.md`）。
- 段階ごとに PROGRESS.md を更新する：できたこと、計測の結果、既知の問題、次にやること。計画の文書は VISION.md と PROGRESS.md のほかに作らない。
- 大きな設計変更（Wasm バックエンドの選択、パッケージ分割の変更、描画方式の変更）と予算の変更は、計測結果と選択肢を示して**ユーザーに確認してから**進める。
- ライセンスは Apache-2.0。ほかの実装を移植するときは、元のライセンスと出典をファイルの先頭と `NOTICE` に書く（配布物に入るものは `NOTICE`、リポジトリの中だけで使うテストデータや比べる相手は `NOTICE-dev.md`）。依存を足す前に AGENTS.md §8.1 の確認をする。
- 公開する文書では、ほかのライブラリと張り合う書き方をしない。ベンチは前に出さない（PROGRESS.md「進め方と名前の決定」）。

## 8. これからの計画

| 段階 | 内容 | 完了条件 |
|---|---|---|
| 0.1.0 | 最初の公開：npm の `mbt-map`、mooncakes の `t-ujiie-g/mbtmap` と `t-ujiie-g/mbtmap_rabbita` を同じ版で出す | 済（2026-11-15） |
| 0.1.1 | 0.1.0 の前に見送った小さい直し、3D レイヤーの半球光、測地バッファを日付変更線と極で切る | 版上げまで済（2026-11-16）。公開はユーザー |
| 単独の移植 | エンジンに依存しない移植を、移植ごとに 1 つのモジュール（`ports/<名前>`、`t-ujiie-g/<名前>`、版は移植ごとに独立）として mooncakes に出す。最初の範囲は 10 個：`clipper`、`draco`、`meshopt`、`lepcc`、`tiff`、`robust`、`pbf`、`mvt`、`proj`、`geodesic`。段階：(1) `clipper` と形の決め、(2) 残りの依存なしの 5 つ、(3) `pbf` と `mvt`、(4) `proj` と `geodesic`（`Trig` は共有の小さいモジュール `trig` に置く：11 個目）、(5) 点検。`@geom.Table` に依存するもの（`tiler`、`relate` など）はその後 | 各モジュールに README（使い方の例）・LICENSE・NOTICE があり、`moon package --list` がその移植だけを入れ、全ターゲットのテストとゴールデンが前と同じで、エンジンの wasm と npm の大きさが変わらない。公開（`moon publish`）はユーザー。済（2026-11-17、11 個とも 0.1.0 を公開） |
| テーブル（0.2.0） | 読み込み・解析・表示を 1 つのテーブルの面にそろえる（下の「テーブルの段階」）。属性の操作、集計と結合、空間結合、読み込みと解析の型の一本化、既存の `Dataset` の面の揃え直し、Arrow と GeoParquet の入出力 | 読む → 絞る → 結合する → 集計する → 描く、が 1 本でつながる example（3 つのショーケース）。属性の操作は既存の実装とのゴールデン。0.1 からの移行の案内。大きさは段階ごとに計測して予算の行を足す |
| padding（0.2.1） | 地図の padding（MapLibre の `setPadding`）：`setPadding` / `getPadding`、`jumpTo`・`easeTo`・`flyTo` の `padding`（補間する）、`fitBounds` / `cameraForBounds` での地図の padding との足し合わせと `absolutePadding`。射影行列の主点をずらし、mercator・globe・地形で消失点ごと動かす。段階：P.1 `core` と `globe` の変換、P.2 `map` と描画、P.3 ファサード・`<mbt-map>`・MoonBit の API・例・文書、点検と版上げ | 済（2026-11-22、版上げまで。公開はユーザー）。地形は MapLibre と比べられず、絵の平行移動の比較（`padding:golden`）で確かめた |
| Phase 21 | 時間・比較・印刷：時刻つきデータの絞り込み（タイムスライダーのコントローラ）、2 つの地図の比較（スワイプ、並べて同期）、概観図、ブックマーク、印刷（ヘッドレスな印刷のコントローラ：用紙・縮尺・解像度を指定し、タイトル・凡例・縮尺・方位記号・出典を配置して、Wasm で PDF を作る。地図は画像で貼るか、線と面をベクトルのまま書く。ベクトルのラベルは使う文字だけのフォントを埋め込む） | A3・300dpi の PDF を作る example。PDF の生成に MoonBit のライブラリを使うなら、§7 と AGENTS.md §8.1 の確認をしてから。段階（2026-12-06 にユーザーと確認）：21.1 タイムスライダー、21.2 比較（カメラの同期とスワイプ）、21.3 概観図とブックマーク、21.4 印刷のレイアウト（用紙・縮尺・解像度と部品の配置）と地図画像の描画、21.5 PDF の生成（地図は画像で貼る。文字は画像）、21.6 フォントの埋め込み（ページが渡す TrueType をサブセットする）、21.7 線と面のベクトル出力（着手の前に設計を確認する）、21.8 3 つのショーケースと文書、点検。印刷の決めごと（2026-12-06 ユーザー判断）：入口は `mbt-map/print`。地図画像は印刷のときだけ作る隠しの地図（用紙の地図枠の大きさ、pixelRatio = dpi/96）で描き、エンジンは変えない。PDF は仕様（ISO 32000）から書く最小のライター（MoonBit、専用のワーカー、圧縮はホストの `CompressionStream`）で、一致させる参照実装がないので §7 の「移植は参照と一致」の外とし、ゴールデンは構造（qpdf）・読み戻し（pdf.js）・埋めた画素が元と 0 differ で確かめる。済（2026-12-27、点検まで。21.8 は 2026-12-25）。0.3.0 として公開（2026-12-27） |
| 以降 | §5 の「後回し」 | 需要を見て判断 |

### テーブルの段階（Phase 21 の前、0.2.0）

ねらい：データの持ち方はすでに列指向の 1 つの形（`@geom.Table`、§4）なので、その上の操作を「テーブルを受けてテーブルを返す」にそろえ、属性の操作を足す。移植した計算（Clipper2、JTS の relate、proj4js など）と、ワーカーに置く作りは変えない。

決めたこと（2026-11-17、ユーザー判断）：
- 範囲：属性の操作（列の選択、行の絞り込み、列の計算、並べ替え、グループごとの集計、属性での結合）、空間結合、`mbt-map/data` の `DataTable` と `mbt-map/analysis` の `Dataset` の一本化、Arrow と GeoParquet の入出力。
- 条件と計算はスタイルの式で書く（`["==", ["get", "kind"], "park"]`）。ワーカーの中で評価し、行をメインスレッドに出さない。JavaScript の関数は受けない。
- 既存の面は揃え直す（残して足すのではない）。番号の配列を返すメソッドや Feature の配列を取る関数は、テーブルを受けて返す形に直す。壊れる変更なので 0.2.0 とし、移行の案内を書く。

段階（1 つずつ PR。設計の判断は、その段階の初めに計測と選択肢を示して確認する）：

| 段階 | 内容 | 初めに決めること |
|---|---|---|
| T.1 面の設計と型の一本化 | 新しい面の一覧（いまのメソッドとの対応表）を docs に書き、`read()` の結果をそのまま解析と描画に渡せる 1 つの型にする | 型をどの入口に置くか、データをどのワーカーが持つか（いまは data と analysis で別）。入口の大きさ（`mbt-map/data` 5.1/6KB、`mbt-map/analysis` 8.7/9KB）を計測して選ぶ |
| T.2 属性の操作 | 列の一覧と型、列の値の取り出し、`select`・`filter`・`mutate`・`sort`・先頭の行。式の評価器を入れた wasm を、初めて使うときに読む（解析ワーカーは 30.3/31KB で余裕がない。評価器は約 20KB） | 新しい wasm の予算の行。名前（pandas 風か dplyr 風か） |
| T.3 集計と結合 | `groupBy` と集計（数、合計、平均、最小、最大、中央値など）、属性での結合（内部・左） | 集計の種類。欠けた値（null）の扱い |
| T.4 空間結合と揃え直し | 空間関係や最近傍で相手の属性を付けたテーブルを返す。`search`・`relate`・`pointsWithin`・`nearest` などの番号の配列を返すものと、`splitFeatures`・`mergeFeatures` を、テーブルの面に直す | どれを改名し、どれを消すか（T.1 の対応表を確定する） |
| T.4b 描画への直結 | GeoJSON ソースの `data` にテーブルを渡すと、バッファのままタイルを作るワーカーへ送る（メインスレッドで GeoJSON に直さない） | GeoJSON ワーカー（37.0/37KB）に入れるか、別の経路にするかを計測して選ぶ |
| T.5 Arrow | Arrow IPC（GeoArrow の拡張型つき）の読み書き。バッファのまま DuckDB-WASM や Arquero と受け渡せる | 入口を分けるか。比べる相手（apache-arrow）は bench だけに入れる |
| T.6 GeoParquet | 読み込み（書き出しは需要を見て）。§5 の「後回し」から移す。ファイル全体を読む。圧縮なし・snappy・gzip | 圧縮（snappy、zstd、gzip）をどこまで読むか、展開を移植するか依存にするか（§7 と AGENTS.md §8.1 の確認） |
| T.6b zstd | zstd の展開を MoonBit に移植し（参照実装とのゴールデン）、Parquet のページと Arrow のバッファで使う | wasm の置き場所と予算 |
| T.6c 範囲と列を絞って読む | `bbox` と `columns` で、要る行グループと列だけを Range リクエストで取る（行グループの統計か GeoParquet 1.1 の bbox 列） | オプションの形、bbox 列が無いファイルの扱い |
| T.7 例・文書・移行 | 3 つのショーケースに「読む → 絞る → 結合 → 集計 → 描く」を足す。`docs/data.md` と `docs/analysis.md` を書き直し、0.1 からの移行の対応表を載せる | なし |
| T.8 点検と 0.2.0 | リファクタリングとセキュリティの点検、版上げ | なし |

T.1 で決めたこと（2026-11-17、ユーザー判断）：
- 入口：新しい `mbt-map/table` に、読み書き（`read`・`parse`・`write`）と `Table`（操作はメソッド）を置く。`mbt-map/data` はラスタ（GeoTIFF、再投影のタイル）、`mbt-map/analysis` はテーブルでないもの（標高グリッド、座標変換、クラス分け）。
- データの居場所：読んだ直後はページ（メインスレッド）のバッファのまま。最初の操作で解析ワーカーへ移す（transfer、コピーなし）。読んで描くだけのページは解析ワーカーを読まない。
- 描画への直結：ソースの `data` にテーブルをそのまま渡せるようにする（段階 T.4b を足した）。

面の対応（T.1 の時点。T.4 で確定する）：

| 0.1 | テーブルの段階 | いつ |
|---|---|---|
| `mbt-map/data` の `read`・`parse`・`write`・`formatOf` | `mbt-map/table` の同じ名前 | T.1 で移した |
| `DataTable` と `Dataset` | `Table`（1 つの型） | T.1 |
| `DataTable.toGeoJSON()`（同期） | `Table.toGeoJSON()`（Promise） | T.1 |
| `DataTable.tableBytes()` | なし（テーブルをそのまま使う） | T.1 で消した |
| `load(geojson)` | `fromGeoJSON(geojson)` | T.1。`mbt-map/analysis` の別名 `load`・`Dataset` は T.7 で消した |
| `load(dataTable)` | 要らない（`read` の結果がそのままテーブル） | T.1 |
| `grid`・`defineCrs`・`Network` | `mbt-map/table`（`mbt-map/analysis` からも出す） | T.1 |
| `areas`・`lengths`・`centroids`・`bboxes`（配列を返す） | そのまま。`derive({ area: await t.areas() })` で列にできる | T.2 |
| （なし） | `select`・`filter`・`derive`・`orderby`・`slice`・`array`・`columnTypes`（Arquero の名前） | T.2 |
| `search`・`nearest`・`pointsWithin`（番号の配列） | `filter(番号の配列)` に渡せる | T.2 |
| （なし） | `groupby(...).rollup(集計)`・`rollup(集計)`・`join(other, on, { left, suffix })`（Arquero の名前） | T.3 |
| `relate`（番号の組の配列） | そのまま残す（行の組が欲しいとき用）。結合したテーブルは `spatialJoin(other, { predicate, left, suffix })` | T.4 |
| （なし） | `nearestJoin(other, { k, maxDistance, left, suffix })` | T.4 |
| `collect` | 消した。`spatialJoin(other, { rollup: 集計 })`（左の行ごとに相手の値を集計。ジオメトリは残る） | T.4 |
| `dbscan`・`kmeans`（番号の配列） | 列を足したテーブルを返す（`cluster`・`dbscan`、`cluster`・`centroid_x`・`centroid_y`） | T.4 |
| `dissolve()` | `dissolve({ by })` でグループごとにも | T.4 |
| `splitFeatures`・`mergeFeatures`（Feature の配列） | `mbt-map/analysis` にそのまま残す（`mbt-map/draw` の `geometry` に渡す Feature 用の口で、中身はテーブルの `split`・`merge`） | T.4 |
| `simplify`・`buffer`・`clip` などテーブルを返すもの | そのまま | – |
| `DemGrid`・`loadDem`・`loadGrid`・`sampleDem`・`transform`・クラス分け | `mbt-map/analysis` のまま | – |

T.2 で決めたこと（2026-11-18）：
- 名前は Arquero にそろえる（ユーザー判断）：`select`・`filter`・`derive`・`orderby`・`slice`、T.3 で `groupby`・`rollup`・`join`。
- 属性の操作の wasm（`table.wasm`）の予算は 45KB（ユーザー判断。T.3 で 50KB）。式は wasm の中でコンパイルする（計測：ページの JS でコンパイルすると 41.8KB + 評価だけの wasm 25.5KB、wasm の中なら 36.6KB の 1 つ）。
- `derive` は式のほかに、行ごとの値（型付き配列か `{ values }`）も受ける。番号や値の配列を返す既存のメソッドの結果を、そのまま列にできる。

T.3 で決めたこと（2026-11-18、ユーザー判断）：
- 集計は 14 種：`count`・`valid`・`distinct`・`sum`・`mean`・`min`・`max`・`median`・`any`・`variance`・`stdev`・`quantile`・`mode`・`product`。
- 集計は式と同じ配列の形で書く（`["sum", 列名か式]`）。集計は一番外側だけで、集計どうしの計算は `derive` をつなぐ。
- `groupby` → `rollup` の結果はジオメトリなし。地図に出すときは元の表に `join` で戻す。グループごとの dissolve を足すかは T.4 の初めに伺う。
- 欠けた値は Arquero のとおり：集計は null・キーなし・NaN を飛ばし、値が無ければ null。`join` は null のキーを合わせない。
- `table.wasm` の予算は 50KB（45KB から。計測：45,616 バイト。結合 約 1.9KB、グループ化と集計の土台 約 2.9KB、統計の 4 種 約 0.5KB）。

T.4 で決めたこと（2026-11-18、ユーザー判断）：
- 空間結合の名前は `spatialJoin` と `nearestJoin`。
- `relate` は残し、`collect` は消して `spatialJoin` の `rollup` オプションにする。
- `dbscan` と `kmeans` は列を足したテーブルを返す。
- グループごとの `dissolve({ by })` を足す。

T.4b で決めたこと（2026-11-18、ユーザー判断）：
- テーブルは GeoJSON ワーカーがバイト列のまま読む。予算は GeoJSON ワーカー 37 → 39KB、式つきの版 57 → 59KB（計測：38,309 と 57,774 バイト）。

T.5 で決めたこと（2026-11-19、ユーザー判断）：
- 口は `mbt-map/table` に足す：`read` が `.arrow`・`.arrows`・`.feather` を読み、`fromArrow(bytes)` と `table.toArrowIPC()`（Arquero の名前）。
- 書くときのジオメトリは `geoarrow.wkb` が既定、`{ geometry: "native" }` で GeoArrow のネイティブ型（種類が混ざる表は断る）。
- 読み書きは新しい `arrow.wasm`（データワーカーが初めて使うときに読む）。予算 30KB。LZ4 フレームで圧縮したバッファも読む（ZSTD は断る。T.6 で圧縮をどこまで読むかと一緒に伺う）。

T.6 で決めたこと（2026-11-19、ユーザー判断）：
- 圧縮は snappy と gzip（gzip はブラウザの DecompressionStream）。zstd は次の段（T.6b）で MoonBit に移植する。依存は増やさない。
- 範囲と列を絞って読む所まで入れる（T.6c）。まずファイル全体を読む T.6 を出す。
- Parquet は `parquet.wasm` に分ける（予算 24KB。計測：分けて 22,755、Arrow と 1 つにすると 38,889 バイト）。

T.6b で決めたこと（2026-11-19、ユーザー判断）：
- zstd は単独の `zstd.wasm`（予算 7KB）。Parquet と Arrow の wasm が圧縮された部分を並べ、ワーカーが zstd.wasm で展開して渡す（gzip と同じ流れ）。
- `data-arrow.js` は自分の行（1.5KB）に分ける。`arrow.wasm` は 30KB のまま。

T.6c で決めたこと（2026-11-19、ユーザー判断）：
- `bbox` はファイルの座標で受ける（FlatGeobuf と同じ）。行は、ジオメトリの箱が `bbox` にかかるものを残す。
- 範囲の手がかり（GeoParquet 1.1 の `covering` の列と行グループの統計）が無いファイルは、全部読んで行を絞る。
- 予算：`parquet.wasm` 24 → 27KB、`data-arrow.js` 1.5 → 3KB。

守ること：
- ゴールデン：属性の操作と集計は、既存の実装（候補は Arquero）と結果を比べる。Arrow は apache-arrow、GeoParquet は既存の読み手と比べる。比べる相手は `bench/` だけに入れる。
- 大きさ：入口と wasm を足すたびに `npm/scripts/size.mjs` に行を足す。表示ワーカーと解析ワーカーには式の評価器を入れない（§4、AGENTS.md §4）。
- 信頼できない入力：Arrow と Parquet の読み手は、オフセットと長さをすべて検査し、行と列とセルの数に上限を置く（AGENTS.md §8.2）。
- 性能を言うときは `bench/` のスクリプトで測る（100 万行の絞り込みと集計を、同じ操作の Arquero と並べて記録する。張り合う書き方はしない：§7）。

- 各 Phase の初めに、範囲・段階・完了条件をユーザーと確認する。段階ごとに 1 つの PR にする。
- 各 Phase の完了条件には、その機能を `examples/` のショーケースに足すことを含める。
- Phase が終わったら、足したものにリファクタリングとセキュリティの点検（AGENTS.md §7、§8）をしてから次へ進む。
