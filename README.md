# 2026年度「計算機システム（演習）」第4回　機械語の分解と命令デコード

**目次**

[1．学習目標](#learning) ｜ [2．前後の回との関係](#connection) ｜ [3．必要なツール](#tools) ｜ [4．確認済み環境](#environment) ｜ [5．取得・更新](#clone) ｜ [6．ファイル構成](#files) ｜ [7．編集範囲](#editing) ｜ [8．JavaとRARSの準備](#setup) ｜ [9．環境検査](#check) ｜ [10．例題1](#observe) ｜ [11．例題2](#fields) ｜ [12．例題3](#mini) ｜ [13．課題A](#task-a) ｜ [14．課題B](#task-b) ｜ [15．makeターゲット](#targets) ｜ [16．未完成表示](#unfinished) ｜ [17．レポートと提出](#report) ｜ [18．トラブルシューティング](#troubleshooting) ｜ [19．出典](#sources)

<a id="learning"></a>
## 1．学習目標

RARSのText Segmentでアセンブリと32ビット機械語を照合し，シフトとマスクでフィールドを取り出す．最後に，取り出した値から `add`，`sub`，`and`，`or`，`addi` を判定する．例題を順に実行してから課題A・Bに取り組む．**配布直後は両課題とも未完成**である．

<a id="connection"></a>
## 2．前後の回との関係

第3回では，アセンブリを書いてレジスタや配列の値を変えた．今回は，入力された命令語を `.data` から数値として読み取る．第5～7回のプロセッサシミュレータでは，`rs1` と `rs2` がレジスタの読み出し先を，`rd` が書き込み先を指定する．判定結果に応じてALUの演算と第2入力（レジスタ値または符号拡張した即値）を選ぶ．今回はフィールドの抽出と判定までを実装する．

<a id="tools"></a>
## 3．必要なツール

Git，GNU Make 3.81以上，Java 8以上，RARS v1.6，テキストエディタを用意する．macOS・GNU/Linuxでは標準シェル，WindowsではWindows PowerShell 5.1を使う．第3回で準備済みのツールを利用できる．

<a id="environment"></a>
## 4．確認済み環境

| 環境 | 確認した範囲 |
| --- | --- |
| macOS 27.2.1・Apple M4（arm64），Git 2.56.1，GNU Make 3.81，Oracle Java 1.8.0_511-b33，RARS v1.6 | CLIを確認した．RARS GUIはプロセスが起動したところまで確認した．Text Segmentと設定画面は未確認． |
| Debian GNU/Linux 13.6（x86_64），GNU Make 4.4.1，OpenJDK 21.0.12.1，RARS v1.6 | CLIで例題，未完成課題，隔離した正解・別解，誤実装，異常系，日本語・空白パス，読取り専用HOME，timeout，dump，PIDの後始末を確認した．DebianのGUIは対象外． |

Windows x64と西8計算機実習室のGNU/LinuxはTAによる実機確認を予定している．

<a id="clone"></a>
## 5．教材の取得・更新

書き込み可能なフォルダーで実行する．以降のコマンドはすべて `Makefile` のある教材ルートで使う．

```sh
git clone https://github.com/compsys-titech/compsys-ex04.git
cd compsys-ex04
make help
```

更新前に，自分が編集した `tasks/` を教材の外にコピーして保管する．`git status --short` で編集状況を確認し，`git pull --ff-only` で更新する．手元の変更と競合したときは作業内容を残したまま教員・TAへ相談する．

<a id="files"></a>
## 6．ファイル構成

| 場所 | 内容 |
| --- | --- |
| [examples/encoding_observe.s](examples/encoding_observe.s) | Text Segmentで符号化を観察する |
| [examples/field_extract.s](examples/field_extract.s) | R形式とaddiのフィールドを抽出して表示する |
| [examples/mini_decoder.s](examples/mini_decoder.s) | add・sub・unknownを表示する |
| [tasks/extract_task.s](tasks/extract_task.s)，[tasks/decode_task.s](tasks/decode_task.s) | 課題A・Bの編集対象 |
| [tests/cases.tsv](tests/cases.tsv) | グループ，検査ID，ソース，入力種別，命令語，期待stdout．`\n` は改行，出力欄の `-` は0バイト |
| [tests/](tests/) の `*.original.s` | 課題の編集範囲を照合するための配布時のソース |
| [Makefile](Makefile)，[tools/](tools/) | 実行・照合用のスクリプト，環境確認用アセンブリ，RARS同一性確認用の値 |
| [report/README.md](report/README.md)，[Word雛形](report/ex04-report-template.docx) | 第4回レポートの正式記入ガイドと編集用雛形 |
| [build/](build/) | 実行ごとの標準出力，診断，dumpなどの一時記録 |
| [AGENTS.md](AGENTS.md)，[.gitignore](.gitignore)，[.gitattributes](.gitattributes) | 保守およびGit管理用の設定 |

<a id="editing"></a>
## 7．編集範囲

編集するのは **`tasks/` の2ファイルの `# BEGIN TODO` と `# END TODO` の間**だけである．マーカー行，入力データ行，表示処理は配布時のまま使う．ファイルはUTF-8で保存する．範囲比較はLFとCRLFの両方に対応する．独自の入力をGUIで試すときは，教材の外に観察用コピーを作り，そのコピーの入力行を変更する．自動検査も一時コピーだけを使用する．

<a id="setup"></a>
## 8．JavaとRARSの準備

`git --version`，`make --version`，`java -version` で実際のバージョンを確認する．Javaがない場合はOS・CPUに合うTemurinのアーカイブをホームのツール用フォルダーへ展開できる．macOSでは `Contents/Home` の下に `bin/java` がある．管理PCでツールが使えない場合は教員・TAへ相談する．[Temurinのアーカイブ導入手順](https://adoptium.net/installation/archives/)

公式ReleaseのAssetsから `rars1_6.jar` を取得し，ホームの `compsys-tools` フォルダーに置く．同名ファイルがあれば先にサイズとハッシュを確認する．使用するJARは **1,860,244バイト**，SHA-256は下記の値である．この値は公式URLから取得したファイルの同一性確認用に計算した．[公式Release](https://github.com/TheThirdOne/rars/releases/tag/v1.6) ・ [公式JAR](https://github.com/TheThirdOne/rars/releases/download/v1.6/rars1_6.jar)

```text
780f730eb457b1ba609e968accc2c8b77d8f92c3d9dbf30cc7fdb3cfb14e8c24
```

| 探索対象 | 優先順 |
| --- | --- |
| Java | `JAVA`（実行ファイル），`JAVA_HOME/bin/java`（Windowsは `java.exe`），PATH上のJava |
| RARS | `RARS_JAR`（JARファイル），`COMPSYS_TOOLS/rars1_6.jar`，ホームの `compsys-tools/rars1_6.jar` |

標準配置なら環境変数の指定は不要である．別の配置を使うときは次の例を実際のパスに合わせ，今の端末だけで設定する．明示したパスに誤りがあると検査は停止する．

```sh
export JAVA_HOME="$HOME/compsys-tools/展開したJDK/Contents/Home"
export RARS_JAR="$HOME/演習ツール/rars1_6.jar"
```

```powershell
$env:JAVA_HOME = "$HOME\compsys-tools\展開したJDK"
$env:RARS_JAR = "$HOME\演習ツール\rars1_6.jar"
```

Windowsで第3回のGNU Makeを使う場合は，同じPowerShellウィンドウで実行する．必要なら `Set-Alias make "展開先の絶対パス\bin\make.exe"` で現在のウィンドウに割り当てる．

<a id="check"></a>
## 9．環境検査

`make check` を実行する．JavaとRARSの探索元・版・SHAに続き，`CHECK-IO`，`CHECK-RV32`，`CHECK-MEMORY` がすべて `PASS` になることを確認する．整数41を入力し，RV32で42を表示し，同じ実行直後のDefaultメモリ `0x10010000` に42があることを実測する．CLIの設定は実行ディレクトリに隔離される．

<a id="observe"></a>
## 10．例題1　Source・Basic・Codeを観察する

`make gui` でRARSを開き，Settingsで64-bitモードをオフ，Memory Configurationを **Default** にする．File → Openで `examples/encoding_observe.s` だけを開く．Run → Assembleの後，Execute → Text Segmentで `# observe` の各行を横に読む．**Codeが32ビットの命令語**であり，Addressはその配置先である．

| Source | Basic（RARS v1.6のCLI表示） | Code |
| --- | --- | --- |
| `add t0, t1, t2` | `add x5,x6,x7` | `0x007302b3` |
| `addi t0, t1, -1` | `addi x5,x6,0xffffffff` | `0xfff30293` |
| `addi t0, t1, 10` | `addi x5,x6,10` | `0x00a30293` |
| `lw t0, 8(t1)` | `lw x5,8(x6)` | `0x00832283` |
| `sw t0, 8(t1)` | `sw x5,8(x6)` | `0x00532423` |

`t0=x5`，`t1=x6`，`t2=x7`．GUIの表示基数によって数値の表記は変わる．`lw` はI形式，`sw` はS形式で，即値の配置が異なる．この例では `t1` を確保済みの領域に初期化する．符号化の観察にはAssembleまででよい．`make examples` の `EX1-ENCODING` はRARSのText Segment dumpと安全な終了を検査する．

<a id="fields"></a>
## 11．例題2　フィールドを取り出す

`examples/field_extract.s` は `r_inst` と `i_inst` の2語をデータとして読む．R形式の上位12ビットは `funct7 | rs2`，addiの同じ位置は符号付き `imm[11:0]` である．番号の抽出では，フィールドの下端をbit 0まで論理右シフトし，必要な幅だけ残す．addiの即値はbit 31を符号として復元する．レジスタ欄に表示されるのは0～31の番号である．

| 入力 | bit 31からbit 0への並び |
| --- | --- |
| R形式 | `funct7[31:25] ｜ rs2[24:20] ｜ rs1[19:15] ｜ funct3[14:12] ｜ rd[11:7] ｜ opcode[6:0]` |
| addi | `imm[31:20] ｜ rs1[19:15] ｜ funct3[14:12] ｜ rd[11:7] ｜ opcode[6:0]` |

`EX2-FIELDS` の入力は `0x007302b3`，`0xfff30293`．例題2と課題Aの正式出力は次の2行である．各値は10進整数，区切りは半角空白1個，各行末に改行が1個入る．

```text
R opcode=51 rd=5 funct3=0 rs1=6 rs2=7 funct7=0
I opcode=19 rd=5 funct3=0 rs1=6 imm=-1
```

<a id="mini"></a>
## 12．例題3　小さなデコーダ

`examples/mini_decoder.s` は `inst_word` を読み，`add`，`sub`，`unknown` のいずれか1語と改行を出す．初期値 `0x407302b3` の出力は `sub`．`opcode=0x33`，`funct3=0` のときに `funct7` の7ビットすべてを見て区別する．`unknown` はこのデコーダの対応外を示す．有効なRISC-V命令もここに含まれる．

<a id="task-a"></a>
## 13．課題A　命令語を分解する

`tasks/extract_task.s` のTODOに入った時点で，`t0` は `r_inst` のR形式1語，`t1` は `i_inst` のaddi 1語を保持する．シフト・マスク・符号拡張で各値を求め，次の配列に1項目1ワードで格納する．配布済みの表示処理が配列を読み，例題2と同じ書式で出力する．作業レジスタは自由に選べる．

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

`make test-b` でオペランドを変えた場合と対応外の組合せを確かめる．命令名は表のフィールドだけで決まる．入力語にジャンプして演算を実行したり，32ビット値の一覧から答えを選んだりしてはいけない．判定順，ラベル名，作業レジスタは自由である．

<a id="targets"></a>
## 15．makeターゲット

| コマンド | 内容 | 配布時 |
| --- | --- | --- |
| `make help` | コマンドと編集対象を表示 | 成功 |
| `make check` | Java・RARS・RV32・Defaultと入出力・dumpを検査 | 成功 |
| `make examples` | 3例題を実行し，符号化と出力を照合 | 成功 |
| `make test-a`，`make test-b` | 編集範囲と課題の動作を入力別に検査 | 各々未完成 |
| `make test` | A・Bを順に実行し，両方の結果を表示 | 両方未完成 |
| `make all` | 環境検査と例題 | 成功 |
| `make clean` | 当runnerが作った `build/run.*` を削除 | 成功 |
| `make gui` | 通常のPreferencesでRARS GUIを起動 | 閉じるまで待機 |

`help` と `clean` はJava・RARSがない環境でも使える．ログが必要なら `clean` の前に教材外へ保存する．公開テストの入力と正式IDは [cases.tsv](tests/cases.tsv) を参照する．

<a id="unfinished"></a>
## 16．未完成課題の表示

配布直後の `make test` では `[A-STATE] UNFINISHED` と `[B-STATE] UNFINISHED` が両方出る．マーカーと保護行が一致し，未実装のプログラムをRARSでassemble・実行して正常終了を確認した状態である．実装後に出力が違う場合は，たとえば `[A-I-MIN] FAIL` のように検査IDが出る．

runnerは成功時に0，未完成や出力不一致で1，環境不良で2を返す．GNU Make自身の終了値はレシピが失敗すると通常2になる．テスト合格は公開した入力での検査結果であり，配点・成績はコードと説明も含めて評価する．

<a id="report"></a>
## 17．レポートと提出

1. **課題Aの実画面1枚**．R形式の1命令を「観察R」，負の即値を持つaddiを「観察I」とする．観察用ソースに2命令を書き，Assembleする．Text Segmentの列見出しと，両方のSource・Basic・Codeを1枚に収める．2行のCode値を，課題Aの観察用コピーの対応する入力行へ写す．
2. **同じ2命令の分解図**．16進8桁のCodeに対してbit 31から0へ横に区切り，範囲・幅・名前・2進値・10進または16進値を示す．各フィールドのシフト量，使用したマスクとその幅，実際の抽出結果を図と照合する．負の即値は12ビットの符号なし値，符号拡張後の32ビット値，符号付き10進値を区別する．
3. **課題Bの判定図または判定表1件**．5命令とunknownに至る条件を，自分のコードの比較・分岐・ラベルへ対応付ける．観察Iとunknown 1件について，入力語，調べたフィールド，通過条件，実際の出力を順に示す．addiの上位12ビットと判定の関係を説明する．
4. 5命令での実出力，レジスタ番号や即値を変えた結果，対応外の理由を記録する．本文から図番号・観察名で参照し，PDFでもビット列が読めることを確認する．

スライドで案内されている提出名は `学籍番号_ex04_code.zip` と `学籍番号_ex04_report.pdf`，提出先はScience Tokyo LMSである．**第4回課題の締切：Science Tokyo LMSで通知**．

[正式記入ガイド](report/README.md)を読み，[Word雛形](report/ex04-report-template.docx)を教材の外へコピーして記入する．A-1～A-4は観察と抽出，B-1～B-3は判定構造と実出力を扱う．例題7件，課題AはR形式とaddiの組を10件，課題Bは25件（全42件）．公開テストの合否に加えて，編集範囲，自分の実装と図・実測の対応，説明の根拠，提出物の構成と判読性を評価する．装飾や指定外の画像枚数は評価しない．

提出用は `tasks/extract_task.s` と `tasks/decode_task.s` で，変更はTODO内だけとする．実装済みの2ファイルを教材外にコピーして観察する．課題Aのコピーでは専用入力 `r_inst`・`i_inst` に観察R・IのCodeを入れる．課題Bのコピーでは `inst_word` に観察Iとunknown例を順に入れる．

コードZIPの直下は `tasks/`，その中の提出用2ファイルだけを収録する．図と画面はPDFに収め，観察用コピーとWord原稿は手元に保管する．GUIでの圧縮，macOS／GNU/Linux・PowerShellのコマンド例，展開確認の手順は[ガイド第7節](report/README.md#zip)を参照する．

<a id="troubleshooting"></a>
## 18．トラブルシューティング

| 表示・症状 | 確認すること |
| --- | --- |
| `ENV-JAVA`，`ENV-RARS`，`ENV-SHA` | 表示された探索元・パス，Javaの版，公式JARのサイズ・SHAを確認する．誤った環境変数は現在の端末で直す． |
| `ENV-LOCALE`，`ENV-PREFS` | UnixではシェルをC localeで動かし，Java用にUTF-8 localeを実測して選ぶ．`locale-probes.txt` と診断を教員・TAへ示す．一時ディレクトリの書き込み権限も確認する． |
| Windowsでスクリプトが起動しない | GNU MakeとWindows PowerShell 5.1の有無を確認する．組織の実行ポリシー等で制限されている場合は，表示されたメッセージを教員・TAへ示す． |
| `A-SCOPE`／`B-SCOPE` | マーカーの個数・順序・保護行を `tests/*.original.s` と照合する．自分のコードは別に保管する． |
| `RUN`，`FAIL stdout` | `build/run.*/` の対象IDにある `stderr.txt`（診断）と `stdout.txt`（実出力）を読む．assemble errorと実行時例外を区別し，半角空白，改行，負数の符号も確認する． |
| 画面と入力が一致しない | AddressとCodeを見分け，複数のソースをまとめてassembleする設定を外す．レジスタ別名と番号の対応を確認する． |
| 上限到達・dump欠落 | 1回のJava起動に実時間20秒，RARSに100,000命令，出力に約1 MiBの上限がある．終了経路と出力回数を見る．新しい実行のdumpで照合する． |

<a id="sources"></a>
## 19．出典

- 授業スライド「計算機システム（演習）」2026年度第4回，MCS.T233．
- R形式・即値・命令の符号化．[RISC-V International RV32I](https://docs.riscv.org/reference/isa/v20260120/unpriv/rv32.html) ・ [riscv-opcodesの基本命令定義](https://github.com/riscv/riscv-opcodes/blob/master/extensions/rv_i)
- シミュレータ，コマンドラインと環境呼出し．[RARS v1.6](https://github.com/TheThirdOne/rars/releases/tag/v1.6) ・ [Command line](https://github.com/TheThirdOne/rars/wiki/Using-the-command-line) ・ [Environment Calls](https://github.com/TheThirdOne/rars/wiki/Environment-Calls)
