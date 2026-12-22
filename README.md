# 2026年度「計算機システム（演習）」第4回　機械語の分解と命令デコード

**目次**

[1．学習目標](#learning) ｜ [2．前後の回との関係](#connection) ｜ [3．必要なツール](#tools) ｜ [4．確認済み環境](#environment) ｜ [5．取得・更新](#clone) ｜ [6．ファイル構成](#files) ｜ [7．編集範囲](#editing) ｜ [8．JavaとRARSの準備](#setup) ｜ [9．環境検査](#check) ｜ [10．例題1](#observe) ｜ [11．例題2](#fields) ｜ [12．例題3](#mini) ｜ [13．課題A](#task-a) ｜ [14．課題B](#task-b) ｜ [15．makeターゲット](#targets) ｜ [16．未完成表示](#unfinished) ｜ [17．レポートと提出](#report) ｜ [18．トラブルシューティング](#troubleshooting) ｜ [19．出典](#sources)

<a id="learning"></a>
## 1．学習目標

RARSで，アセンブリの命令がどのような32ビットの機械語（命令語）になるかを観察する．命令語の中で，演算の種類やレジスタ番号などを表すビットのまとまりを**フィールド**と呼ぶ．例題を順に試してから，課題Aではシフトとマスクでフィールドを取り出し，課題Bではその値を使って `add`，`sub`，`and`，`or`，`addi` を判定する．**配布直後は両課題とも未完成**である．

<a id="connection"></a>
## 2．前後の回との関係

第3回では，命令を実行してレジスタや配列の値を変えた．今回は，例題2・3と課題A・Bで，データ領域（`.data`）に置いた命令語を数値として読む．たとえば `sub` を表す命令語を判定しても，その命令語を実行して引き算をするわけではない．

第5～7回で作るプロセッサでは，`rs1`・`rs2` は値を読み出すレジスタの番号，`rd` は結果を書き込むレジスタの番号を表す．判定結果に応じて，算術論理演算器（ALU）が行う演算と，第2入力に使う値（レジスタの値または命令に埋め込まれた定数を，符号を保って32ビットに広げた値）を選ぶ．

<a id="tools"></a>
## 3．必要なツール

Git，GNU Make 3.81以上，Java 8以上，RARS v1.6，テキストエディタを用意する．macOS・GNU/Linuxでは標準シェル，WindowsではWindows PowerShell 5.1を使う．第3回のツールを使える．Windowsで `make` に別名を使う場合は，教材の取得前に同じPowerShellウィンドウで `Set-Alias make "展開先の絶対パス\bin\make.exe"` を実行する．パスは手元のものに置き換える．

<a id="environment"></a>
## 4．確認済み環境

以下では，端末からコマンドを入力して使う操作環境をCLI，画面やメニューで操作する環境をGUIと呼ぶ．

| 環境 | 確認した範囲 |
| --- | --- |
| macOS 27.2.1・Apple M4（arm64），Git 2.56.1，GNU Make 3.81，Oracle Java 1.8.0_511-b33，RARS v1.6 | CLIを確認した．RARS GUIはプロセスが起動したところまで確認した．Text Segmentと設定画面は未確認． |
| macOS 27.3（arm64），GNU Make 3.81，Oracle Java 1.8.0_513，RARS v1.6 | 端末で環境検査，例題，配布時の未完成判定を確認した．Macの画面確認用に同じJavaを別の起動プログラムから呼び出し，RARSで3例題の表示と実行結果も確認した． |
| Debian GNU/Linux 13.6（x86_64），GNU Make 4.4.1，OpenJDK 21.0.12.1，RARS v1.6 | CLIで例題，未完成課題，隔離した正解・別解，誤実装，異常系，日本語・空白パス，読取り専用HOME，timeout，dump，PIDの後始末を確認した．DebianのGUIは対象外． |
| 西8計算機実習室のUbuntu | 各 `make` コマンドの実行結果と終了値を確認した． |
| Windows 11 x64，Windows PowerShell 5.1.26100.9818，Java 21.0.6+7，RARS v1.6 | [確認した教材](https://github.com/compsys-titech/compsys-ex04/tree/46c3d36f30815b94f8116f82eb7bee681af9d67f)では，`make check`（全3件成功），`make examples`（全7件成功），`make clean` の終了値は0だった．配布時の課題A・Bは未完成のため，`make test-a`，`make test-b`，`make test` は想定どおり `UNFINISHED` を表示し，終了値2となった． |

実行が止まった場合は，[第18節](#troubleshooting)に従って教員・TAに連絡する．

<a id="clone"></a>
## 5．教材の取得・更新

書き込み可能なフォルダーで次のコマンドを順に実行する．以降，**教材フォルダー**は第4回の `Makefile` があるフォルダー（通常は `compsys-ex04`）を指す．名前を変えた場合も，そのフォルダーで `make` や `git rev-parse HEAD` を実行する．

```sh
git clone https://github.com/compsys-titech/compsys-ex04.git
cd compsys-ex04
make help
```

更新前に，自分が編集した `tasks/` を教材の外にコピーして保管する．`git status --short` で編集状況を確認し，`git pull --ff-only` で更新する．手元の変更と競合したときは作業内容を残したまま教員・TAへ相談する．

<a id="files"></a>
## 6．ファイル構成

命令語の中で各フィールドをどう並べるかを**命令形式**という．たとえば `add` はR形式，`addi` はI形式である．表中の「検査ID」は，自動検査の各ケースに付けた名前を指す．

| 場所 | 内容 |
| --- | --- |
| [examples/encoding_observe.s](examples/encoding_observe.s) | Text Segmentで符号化を観察する |
| [examples/field_extract.s](examples/field_extract.s) | R形式とaddiのフィールドを抽出して表示する |
| [examples/mini_decoder.s](examples/mini_decoder.s) | `add`，`sub`，それ以外を表す `unknown` のいずれかを表示する |
| [tasks/extract_task.s](tasks/extract_task.s)，[tasks/decode_task.s](tasks/decode_task.s) | 課題A・Bの編集対象 |
| [tests/cases.tsv](tests/cases.tsv) | グループ，検査ID，ソース，入力種別，命令語，期待する標準出力（stdout）．`\n` は改行，出力欄の `-` は0バイト |
| [tests/](tests/) の `*.original.s` | 課題の編集範囲を照合するための配布時のソース |
| [Makefile](Makefile)，[tools/](tools/) | 実行・照合用のスクリプト，環境確認用アセンブリ，RARS同一性確認用の値 |
| [report/README.md](report/README.md)，[Word雛形](report/ex04-report-template.docx) | 第4回レポートの正式記入ガイドと編集用雛形 |
| [build/](build/) | 実行ごとの標準出力，診断，メモリなどの内容を保存したファイル（dump）などの一時記録 |
| [AGENTS.md](AGENTS.md)，[.gitignore](.gitignore)，[.gitattributes](.gitattributes) | 保守およびGit管理用の設定 |

<a id="editing"></a>
## 7．編集範囲

教材フォルダー内で編集するのは **`tasks/` の2ファイルの `# BEGIN TODO` と `# END TODO` の間**だけである．マーカー行，入力データ行，表示処理は配布時のまま使う．ファイルはUTF-8で保存する．範囲比較はLFとCRLFの両方に対応する．独自の入力をGUIで試すときは，教材の外に観察用コピーを作り，そのコピーの入力行を変更する．自動検査で入力を差し替えるときも，検査用の一時コピーだけを変更する．

<a id="setup"></a>
## 8．JavaとRARSの準備

`git --version`，`make --version`，`java -version` でバージョンを確認する．Java 8以上が使える場合は再インストールしなくてよい．Javaがない場合は，OSとCPUに合う[Temurinのアーカイブ](https://adoptium.net/installation/archives/)を展開し，下の表に従って実行ファイルの場所を指定する．管理されているPCで準備できない場合は教員・TAへ相談する．

公式ReleaseのAssetsから `rars1_6.jar` を取得し，ホームの `compsys-tools` フォルダーに置く．同名ファイルがあれば先にサイズとハッシュを確認する．使用するJARは **1,860,244バイト**，SHA-256は下記の値である．この値は公式URLから取得したファイルの同一性確認用に計算した．[公式Release](https://github.com/TheThirdOne/rars/releases/tag/v1.6) ・ [公式JAR](https://github.com/TheThirdOne/rars/releases/download/v1.6/rars1_6.jar)

```text
780f730eb457b1ba609e968accc2c8b77d8f92c3d9dbf30cc7fdb3cfb14e8c24
```

| 探索対象 | 優先順 |
| --- | --- |
| Java | `JAVA`（実行ファイル），`JAVA_HOME` の下の `bin/java`（Windowsは `bin/java.exe`），`PATH` 上のJava |
| RARS | `RARS_JAR`（JARファイル），`COMPSYS_TOOLS/rars1_6.jar`，ホームの `compsys-tools/rars1_6.jar` |

各行の左から順に，最初に指定されている設定を使う．パスが誤っていても次の候補には切り替わらない．

- **Java** は `JAVA` と `JAVA_HOME` の両方が未設定のとき，端末がコマンドを探す場所（`PATH`）から探す．任意のフォルダーに展開しただけでは見つからないことがある．その場合は `JAVA` に実行ファイルの絶対パスを指定するか，`JAVA_HOME` に `bin` の一つ上のフォルダーを指定する．
- **RARS** は `RARS_JAR` と `COMPSYS_TOOLS` の両方が未設定なら，ホーム直下の `compsys-tools/rars1_6.jar` を使う．ここに置けばRARS用の設定は不要である．

以下は今の端末だけで設定する例である．必要な行だけを選び，実際のパスに置き換える．最初の例はmacOS用で，GNU/Linuxでは `JAVA_HOME` に展開したJDKの最上位フォルダーを指定する．

```sh
export JAVA_HOME="$HOME/compsys-tools/展開したJDK/Contents/Home"
export RARS_JAR="$HOME/演習ツール/rars1_6.jar"
```

```powershell
$env:JAVA_HOME = "$HOME\compsys-tools\展開したJDK"
$env:RARS_JAR = "$HOME\演習ツール\rars1_6.jar"
```

`JAVA_HOME` や `JAVA` を指定しても，端末で直接 `java -version` と入力したときのJavaと一致するとは限らない．教材で使うJavaは次の手順で確認する．

<a id="check"></a>
## 9．環境検査

`make check` を実行し，`Java executable` と `RARS JAR` で実際に使われたファイルを確認する．JavaとRARSのバージョン，JARのSHA-256に続いて，次の3項目がすべて `PASS` になればよい．入力と照合は自動で行われる．

- `CHECK-IO`　41を入力すると，改行なしで42が出力される．
- `CHECK-RV32`　32ビットのレジスタで論理右シフトを行った結果が正しい．
- `CHECK-MEMORY`　同じ実行の終了後，アドレス `0x10010000` の値が初期値の0から42に変わっている．

コマンドライン（CLI）で自動検査を行うときは，実行ごとに設定の保存先を分ける．検査の記録は `Logs:` に表示されたフォルダーにある．続いて `make examples` を実行し，例題1～3の計7件がすべて `PASS` になることを確認する．

<a id="observe"></a>
## 10．例題1　Source・Basic・Codeを観察する

1. 教材フォルダーで `make gui` を実行する．RARSを閉じるまでこの端末は待機する．
2. **Settings** で `64 bit` をオフ（RV32），`Memory Configuration...` を `Default` にする．`Permit extended (pseudo) instructions and formats` はオン，`Assemble all files in directory` と `Assemble all files currently open` は両方オフにする．
3. 下の表と照合しやすいように `Addresses displayed in hexadecimal` と `Values displayed in hexadecimal` をオンにする．アドレスと値を16進数で表示する設定である．
4. **File → Open ...** で `examples/encoding_observe.s` だけを開き，**Run → Assemble** で機械語に変換する．
5. 観察する5命令には，ソースの行末に `# observe` というコメントが付いている．**Execute** 画面の **Text Segment** で，この5命令に対応する行を探し，1行ずつ **Source**，**Basic**，**Code** を見比べる．**Source** はソースに書いた命令，**Basic** は展開後の基本命令，**Code** はその32ビットの機械語，**Address** はその機械語が置かれたアドレスである．疑似命令など，Sourceの1行が複数の基本命令に展開されることもある．

| Source | Basic（RARS v1.6のCLI表示） | Code |
| --- | --- | --- |
| `add t0, t1, t2` | `add x5,x6,x7` | `0x007302b3` |
| `addi t0, t1, -1` | `addi x5,x6,0xffffffff` | `0xfff30293` |
| `addi t0, t1, 10` | `addi x5,x6,10` | `0x00a30293` |
| `lw t0, 8(t1)` | `lw x5,8(x6)` | `0x00832283` |
| `sw t0, 8(t1)` | `sw x5,8(x6)` | `0x00532423` |

`t0` は5番のレジスタ `x5` の別名で，`t1` は `x6`，`t2` は `x7` を指す．表の最初の `add` で，書き込み先のフィールド `rd` に入るのは番号5を表す `00101` である．レジスタに格納された値はここからは分からない．Basicの数値は表示基数で表記が変わる．

分解にはCode列の32ビット値をそのまま使う．たとえば `0x007302b3` をRARSのデータ領域に置くと，アドレスの小さい順に `b3 02 73 00` と並ぶ（リトルエンディアン）．分解図を描くときにCodeのバイト順を入れ替える必要はない．
`lw` はI形式，`sw` はS形式で，アドレスの計算に使う定数（即値）を入れるビット位置が異なる．この例では `t1` に配列 `buffer` の先頭アドレスを入れる．`lw` はその8バイト先から `t0` へ値を読み込み，`sw` は同じ値を同じ場所に書き戻す．実行前後のメモリの値だけでは，書き込みがあったかを区別できない．符号化の観察にはAssembleまででよい．`make examples` の `EX1-ENCODING` はRARSのText Segmentの記録と正常終了を検査する．

**次の例題へ移るとき**は **File → Close** で現在のソースを閉じ，**File → Open ...** で次のファイルを開く．例題2・3では **Run → Assemble** が終わってから **Run → Go** を選び，**Run I/O** の末尾で今回の出力を読む．前の実行結果が残ることがある．`-- program is finished running ...` はRARSの終了通知である．

同じプログラムを最初から実行し直すときは，必要な結果を先に記録してから **Run → Reset**，**Run → Go** の順に操作する．ソースを編集したときは保存して再度アセンブルする．

<a id="fields"></a>
## 11．例題2　フィールドを取り出す

`examples/field_extract.s` のデータ領域（`.data`）には，次の2つの命令語があらかじめ書かれている．プログラムは `r_inst` と `i_inst` の位置からそれぞれの値を読み込む．キーボードからの入力は不要である．

```asm
r_inst: .word 0x007302b3
i_inst: .word 0xfff30293
```

この例の `add` はレジスタ同士を演算するR形式，`addi` は命令に含まれる定数（即値 `imm`）を使うI形式である．`opcode` は命令の種類を大きく分け，`funct3` と，R形式では `funct7` も使って演算を区別する．

最下位をbit 0とし，表の各列は命令語内の位置を示す．たとえば31～25はbit 31からbit 25までの7ビットである．

| 命令語のビット位置 | 31～25 | 24～20 | 19～15 | 14～12 | 11～7 | 6～0 |
| --- | --- | --- | --- | --- | --- | --- |
| R形式 | funct7 | rs2 | rs1 | funct3 | rd | opcode |
| addi | imm[11:5] | imm[4:0] | rs1 | funct3 | rd | opcode |

レジスタ番号を取り出すには，目的のフィールドの下端をbit 0まで論理右シフトし，マスクで必要な幅だけを残す．マスクは，残す位置を1，それ以外を0にした値で，ビットごとの論理積（AND）に使う．上位12ビットは，R形式では `funct7` と `rs2`，`addi` では合わせて一つの即値 `imm[11:0]` を表す．この例で使う `srai t1, t0, 20` は，命令語を20ビット右にずらし，空いた上位20ビットを元のbit 31（即値のbit 11）と同じ値で埋める．このように符号付きの値を保ってビット幅を広げることを**符号拡張**という．

`make examples` で例題2を検査するケースの識別名が `EX2-FIELDS` である．この検査では，上の2語から取り出した値が次の2行のとおりに出力されるかを確かめる．完成した課題Aでも，同じ2語を使うと同じ出力になる．各値は10進整数，区切りは半角空白1個，各行末に改行が1個入る．

```text
R opcode=51 rd=5 funct3=0 rs1=6 rs2=7 funct7=0
I opcode=19 rd=5 funct3=0 rs1=6 imm=-1
```

`rd=5` は書き込み先に5番のレジスタ（`x5`，別名 `t0`）が指定されているという意味である．レジスタに5が入っているとは限らない．RARSの **Registers** では **Number** が番号，**Value** がその時点の格納値を示す．

2語目の上位12ビットは `1111 1111 1111` である．符号なしで読むと4095だが，符号拡張後は `0xffffffff` となり，符号付き10進数で表示すると `-1` になる．

<a id="mini"></a>
## 12．例題3　小さなデコーダ

`examples/mini_decoder.s` は `inst_word` を読み，`add`，`sub`，`unknown` のいずれか1語と改行を出す．初期値 `0x407302b3` の出力は `sub`．`opcode=0x33`，`funct3=0` のときに `funct7` の7ビットすべてを見て区別する．`unknown` はこのデコーダの対応外を示す．たとえば例題2の `0xfff30293` は有効な `addi` だが，この例題では `unknown`，課題Bの仕様では `addi` となる．`make examples` の `EX3-UNKNOWN-ADDI` ではこの入力を試す．

<a id="task-a"></a>
## 13．課題A　命令語を分解する

`tasks/extract_task.s` のTODOに入った時点で，`t0` には `r_inst` から読み込んだR形式の命令語が，`t1` には `i_inst` から読み込んだ `addi` の命令語が入っている．シフト・マスク・符号拡張で各値を求め，次の配列に1項目1ワード（4バイト）で格納する．表のオフセットは各配列の先頭から数えたバイト数である．配布済みの表示処理が配列を読み，例題2と同じ書式で出力する．作業レジスタは自由に選べる．

| 保存先 | バイトオフセットと項目 |
| --- | --- |
| `r_fields` | 0 opcode，4 rd，8 funct3，12 rs1，16 rs2，20 funct7 |
| `i_fields` | 0 opcode，4 rd，8 funct3，12 rs1，16 符号付きimm |

`make test-a` でレジスタ番号を変えたR形式と，即値が正・負・0・2047・−2048のaddiを試す．同じ処理で全入力を扱うこと．値の直書き，特定の命令語全体との完全一致，入力ごとの答え一覧は禁止する．

<a id="task-b"></a>
## 14．課題B　5命令を判定する

`tasks/decode_task.s` は `inst_word` の1語を `t0` に読み込む．TODO内で判定し，たとえば `out_sub` へ分岐すると配布済みの表示処理が `sub` と改行を出す．出口は `out_add`，`out_sub`，`out_and`，`out_or`，`out_addi`，`out_unknown`．正式出力は対応する小文字1語と行末の改行1個である．

| 出力 | opcode | funct3 | funct7 |
| --- | --- | --- | --- |
| add | 0x33 | 0 | 0x00 |
| sub | 0x33 | 0 | 0x20 |
| and | 0x33 | 7 | 0x00 |
| or | 0x33 | 6 | 0x00 |
| addi | 0x13 | 0 | このフィールドは存在しない |
| unknown | 上のどの条件にも一致しない組合せ | | |

`make test-b` でオペランドを変えた場合と対応外の組合せを確かめる．命令名は表のフィールドだけで決まる．入力語にジャンプして演算を実行したり，32ビット値の一覧から答えを選んだりしてはいけない．判定順，TODO内で追加するラベル名，作業レジスタは自由である．配布済みの出口のラベル名は変えない．

<a id="targets"></a>
## 15．makeターゲット

| コマンド | 内容 | 配布時 |
| --- | --- | --- |
| `make`，`make help` | コマンドと編集対象を表示 | 成功 |
| `make check` | Java・RARS・RV32・Defaultと入出力・dumpを検査 | 成功 |
| `make examples` | 3例題を実行し，符号化と出力を照合 | 成功 |
| `make test-a`，`make test-b` | 編集範囲と課題の動作を入力別に検査 | 各々未完成 |
| `make test` | A・Bを順に実行し，両方の結果を表示 | 両方未完成 |
| `make all` | 環境検査と例題 | 成功 |
| `make clean` | 教材の管理用ファイルがある `build/run.*` を削除 | 成功 |
| `make gui` | 通常のPreferencesでRARS GUIを起動 | 閉じるまで待機 |

`help` と `clean` はJava・RARSがない環境でも使える．ログが必要なら `clean` の前に教材外へ保存する．公開テストの入力と正式IDは [cases.tsv](tests/cases.tsv) を参照する．

<a id="unfinished"></a>
## 16．未完成課題の表示

配布直後は `make test-a` で `[A-STATE] UNFINISHED`，`make test-b` で `[B-STATE] UNFINISHED` が出る．`make test` はAが未完成でもBを調べる．`SCOPE` の `PASS` は編集範囲の検査に通ったことを表す．TODOが空かコメントだけなら，配布プログラムをアセンブルして正常終了を確かめ，**その課題の動作ケースには進まない**．

実装後の動作検査はAが10件，Bが25件で，それぞれ最初の失敗で止まる．たとえば `[A-I-MIN] FAIL` なら，その検査IDの入力と実出力を確認する．実行されなかったケースに合否を付けない．

検査スクリプトの終了値（`Runner exit`）は成功時に0，未完成や出力不一致で1になる．環境検査で停止するとスクリプトは2を返し，`Runner exit` が表示されないこともある．**GNU Makeの終了値はどちらの失敗でも通常2**なので，`UNFINISHED`，`FAIL`，`ENV-` などの表示で原因を見分ける．Windows PowerShellでは各コマンドの直後に `$LASTEXITCODE` で確認できる．

<a id="report"></a>
## 17．レポートと提出

### LMSに提出する2ファイル

| ファイル名 | 内容 |
| --- | --- |
| `学籍番号_ex04_code.zip` | ZIP直下の `tasks/` に，提出用の `tasks/extract_task.s` と `tasks/decode_task.s` の最終版だけを収める． |
| `学籍番号_ex04_report.pdf` | A-1～A-4，B-1～B-3の記録，スクリーンショット，図表と説明をまとめる． |

ファイル名の「学籍番号」を自分の番号に置き換え，**Science Tokyo LMSの第4回提出先に2ファイルをそれぞれ提出する**．

**第4回課題の締切は2027年1月15日（金）23:59（日本時間）．**

### コードZIPの作成

教材フォルダー内でTODOの内側だけを編集した提出用2ファイルを使う．元の入力行を保ち，展開後に両方の内容を確認する．PDF，A-1で作るソース，入力を差し替えたコピー，Word原稿，作図ファイル，ログは同梱しない．[記入ガイド第7節の圧縮・展開手順](report/README.md#zip)を参照する．

### レポートの作成

[Word雛形](report/ex04-report-template.docx)を教材フォルダーの外にコピーし，[記入ガイド](report/README.md)に沿って記入する．従来の雛形に記入済みなら，そのまま使える．転記や追加の記録は不要である．

1. **A-1　2命令を観察する．** 教材フォルダーの外に，課題Aの抽出プログラムとは別の `.s` ファイルを作る（例　`observe.s`）．`add`・`sub`・`and`・`or` から選んだ1命令を「観察R」，負の即値を使う `addi` 1命令を「観察I」として，この2命令を書いて保存する．[例題1の設定](#observe)でこのファイルだけをRARSで開き，**Run → Assemble** を選ぶ．実行は不要である．**Execute** 画面の **Text Segment** で，**Source・Basic・Codeの列見出しと対象2行**が同時に読めるスクリーンショットを1枚撮る．命令と数値の表示を保てば，トリミングや識別用の枠・番号の追加はできる．対応するアセンブリと，Code列の機械語（各16進8桁）を記録する．Address列は配置先を示す．
2. **A-2・A-3　両方の命令語を図示する．** [図の作り方と参照例](report/README.md#figures)を先に読む．別々の2図でも，上段に観察R，下段に観察Iを置いた1図でもよい．bit 31から0までを横に区切り，範囲・幅・名前・2進値・10進または16進の値を示す．負の即値は12ビットの符号なし値，符号拡張後の32ビット値，符号付き10進値を区別する．どちらの配置でも両方の照合表と説明を記入する．**実測値欄はA-4の実行後に埋める．**
3. **A-4　抽出結果を照合する．** 実装済みの `tasks/extract_task.s` を教材フォルダーの外へコピーする．RARSでこのコピーだけを開き，コピーの `r_inst` に観察RのCode，`i_inst` に観察IのCodeをそれぞれ `0x` に続けて16進8桁で入れる．保存し，**Run → Assemble**，**Run → Go** の順に操作する．Run I/Oの出力2行を記録する．観察Rと観察Iのそれぞれについて，図に示した値と実測値を照合し，抽出に使ったシフト量やマスクの幅を確認する．
4. **B-1　判定の流れを示す．** 5命令と `unknown` に至る条件を，自分の比較・分岐・ラベルに対応させ，判定フロー図か判定表のどちらか1件で示す．
5. **B-2　2例の経路を追う．** 実装済みの課題Bの提出用ファイル `tasks/decode_task.s` を教材フォルダーの外へコピーする．RARSでこのコピーだけを開き，`inst_word` だけを観察IのCode，`unknown` となる入力語1件の順に差し替え，その都度保存し，**Run → Assemble**，**Run → Go** の順に実行する．入力語，調べたフィールドの値，通った条件，実出力と判定理由を記録し，`addi` の上位12ビットの扱いを説明する．
6. **B-3　入力を変えて結果を比べる．** 5命令の入出力，R形式でレジスタ番号を変えた結果，`addi` でレジスタ番号と正負の即値を変えた結果，対応外の例と理由を示す．同じ入力語の実出力を記録済みなら，「B-2の『観察I』の行を参照」と書ける．別の入力語の結果や参照先にない説明は該当欄に記録する．必要に応じて行を増やせる．

本文から番号や観察名で図表を参照し，PDFでビット列や条件を判読できることを確認する．例題は7件，課題AはR形式と `addi` の組を10件，課題Bは25件（全42件）である．公開テストの合否に加えて，編集範囲，自分の実装と図・実測の対応，説明の根拠，提出物の構成と判読性を評価する．装飾や指定外の画像枚数は評価しない．

<a id="troubleshooting"></a>
## 18．トラブルシューティング

| 表示・症状 | 確認すること |
| --- | --- |
| `ENV-JAVA`，`ENV-RARS`，`ENV-SHA` | 第8節の優先順と表示されたパス，Javaのバージョン，JARのサイズ・SHA-256を確認する．端末でJavaが動くのに検査が止まる場合は，今回の `Logs:` にある `java-version` や `rars-version` の記録を残す． |
| `ENV-LOCALE`，`ENV-PREFS` | UnixではシェルをC localeで動かし，Java用にUTF-8 localeを実測して選ぶ．`locale-probes.txt` と診断を教員・TAへ示す．一時ディレクトリの書き込み権限も確認する． |
| Windowsでスクリプトが起動しない | GNU MakeとWindows PowerShell 5.1の有無を確認する．組織の実行ポリシー等で制限されている場合は，表示されたメッセージを教員・TAへ示す． |
| `A-SCOPE`／`B-SCOPE` | マーカーの個数・順序・保護行を `tests/*.original.s` と照合する．自分のコードは別に保管する． |
| `RUN`，`FAIL stdout` | 今回の `Logs:` の下で，対象の `検査ID-run`（例　`A-I-MIN-run`）にある `stderr.txt`（診断）と `stdout.txt`（実出力）を読む．アセンブル時と実行時のエラーを区別し，半角空白，改行，負数の符号も確認する． |
| 画面と入力が一致しない | AddressとCodeを見分け，複数のソースをまとめてassembleする設定を外す．レジスタ別名と番号の対応を確認する． |
| 上限到達・dump欠落 | CLIでのJava起動1回に実時間20秒，RARSに100,000命令，出力に約1 MiBの上限がある．終了経路と出力回数を見る．新しい実行のdumpで照合する． |

解決しないときは `make clean` の前に，実行したコマンド，出力全文，今回の `Logs:` のフォルダーがあればその場所を控えて教員・TAへ連絡する．

<a id="sources"></a>
## 19．出典

- 授業スライド「計算機システム（演習）」2026年度第4回，MCS.T233．
- R形式・即値・命令の符号化．[RISC-V International RV32I](https://docs.riscv.org/reference/isa/v20260120/unpriv/rv32.html) ・ [riscv-opcodesの基本命令定義](https://github.com/riscv/riscv-opcodes/blob/master/extensions/rv_i)
- シミュレータ，コマンドラインと環境呼出し．[RARS v1.6](https://github.com/TheThirdOne/rars/releases/tag/v1.6) ・ [Command line](https://github.com/TheThirdOne/rars/wiki/Using-the-command-line) ・ [Environment Calls](https://github.com/TheThirdOne/rars/wiki/Environment-Calls)
