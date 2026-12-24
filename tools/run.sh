#!/bin/sh
# macOS / GNU/Linux用．POSIX sh，標準awk・sed等だけを使用する．
set -u
caller_lc_all=${LC_ALL-}
caller_lc_ctype=${LC_CTYPE-}
caller_lang=${LANG-}
LC_ALL=C; export LC_ALL
cd "$(dirname "$0")/.." || exit 2
action=${1:-help}
child=
stop_child() {
    if [ -n "$child" ]; then
        kill -TERM "$child" 2>/dev/null || :
        sleep 0.2
        kill -KILL "$child" 2>/dev/null || :
        wait "$child" 2>/dev/null || :
        child=
    fi
}
trap 'stop_child' 0
trap 'exit 130' INT
trap 'exit 143' TERM HUP

case "$action" in
help)
    cat <<'HELP'
make help      Show the available commands
make check     Check Java, RARS 1.6, RV32 / Default, I/O and a fresh memory dump
make examples  Observe encodings, extract fields and run the small decoder
make test-a    Check the field extractor on R words and signed addi immediates
make test-b    Check five instruction names and unsupported words
make test      Run both task checks even when A fails
make all       Run check and examples
make clean     Remove this runner's build/run.* directories
make gui       Start RARS with your usual GUI preferences
Edit only the TODO regions in tasks/extract_task.s and tasks/decode_task.s.
Both distributed tasks are UNFINISHED. See README.md for instructions.
HELP
    exit 0;;
clean)
    for dir in ./build/run.*; do
        if [ -d "$dir" ] && [ ! -L "$dir" ] && [ -f "$dir/.compsys-ex04-run" ]; then
            rm -rf "$dir" || exit 2
        fi
    done
    printf '%s\n' 'CLEAN: managed logs and temporary files removed; sources and tools kept'
    exit 0;;
check|examples|test-a|test-b|test|all|gui) ;;
*) printf 'Unknown target: %s\n' "$action" >&2; exit 2;;
esac

mkdir -p build || exit 2
work=$(mktemp -d './build/run.XXXXXX') || exit 2
: > "$work/.compsys-ex04-run"
printf 'Logs: %s\n' "$work"

# CRLFのみ正規化する．改行なしの出力と末尾の裸CRは保持する．
normalise() {
    # Work bytewise: POSIX awk on a text line can discard an embedded NUL.
    od -An -v -tu1 "$1" | awk '
        {
            for (i = 1; i <= NF; i++) {
                byte = $i + 0
                if (cr && byte != 10) printf "%c", 13
                cr = (byte == 13)
                if (!cr) printf "%c", byte
            }
        }
        END { if (cr) printf "%c", 13 }
    '
}

# 監視用の常駐子プロセスは作らず，親がJava PIDを監視・waitする．
bounded() {
    dest=$1; input=$2; shift 2
    mkdir -p "$dest" || return 2
    date -u '+%Y-%m-%dT%H:%M:%SZ' > "$dest/start.txt"
    printf '%s\n' "$@" > "$dest/argv.txt"
    (ulimit -f 2048; exec "$@") < "$input" > "$dest/stdout.txt" 2> "$dest/stderr.txt" &
    child=$!
    printf '%s\n' "$child" > "$dest/pid.txt"
    start=$(date +%s); reason=
    while kill -0 "$child" 2>/dev/null; do
        now=$(date +%s)
        if [ "$((now-start))" -ge 20 ]; then reason='wall-time limit (20 seconds)'; break; fi
        size=$(wc -c < "$dest/stdout.txt"); errsize=$(wc -c < "$dest/stderr.txt")
        if [ "$size" -gt 1048576 ] || [ "$errsize" -gt 1048576 ]; then reason='output size limit'; break; fi
        sleep 0.1
    done
    if [ -n "$reason" ]; then
        stop_child; rc=124
        printf '%s\n' "$reason" > "$dest/limit.txt"
    else
        wait "$child"; rc=$?; child=
    fi
    # A fast flood can hit the file limit between two polling intervals.
    size=$(wc -c < "$dest/stdout.txt"); errsize=$(wc -c < "$dest/stderr.txt")
    if [ -z "$reason" ] && { [ "$size" -ge 1048576 ] || [ "$errsize" -ge 1048576 ]; }; then
        printf '%s\n' 'output size limit' > "$dest/limit.txt"
        rc=124
    fi
    printf '%s\n' "$rc" > "$dest/exit.txt"
    date -u '+%Y-%m-%dT%H:%M:%SZ' > "$dest/end.txt"
    return "$rc"
}

absolute_file() {
    ap=$1
    case "$ap" in */*) ;; *) ap=$(command -v "$ap" 2>/dev/null) || return 1;; esac
    [ -f "$ap" ] || return 1
    (cd "$(dirname "$ap")" && printf '%s/%s\n' "$(pwd -P)" "$(basename "$ap")")
}

select_java_locale() {
    : > "$work/locale-checked.txt"
    : > "$work/locale-probes.txt"
    for locale_candidate in "$caller_lc_all" "$caller_lc_ctype" "$caller_lang" \
        C.UTF-8 C.utf8 en_US.UTF-8 en_US.utf8; do
        [ -n "$locale_candidate" ] || continue
        grep -Fx -e "$locale_candidate" "$work/locale-checked.txt" >/dev/null && continue
        printf '%s\n' "$locale_candidate" >> "$work/locale-checked.txt"
        printf 'Candidate: %s\n' "$locale_candidate" >> "$work/locale-probes.txt"
        locale_charmap=$(env LC_ALL="$locale_candidate" LANG="$locale_candidate" locale charmap 2>> "$work/locale-probes.txt")
        locale_rc=$?
        printf 'Exit: %s; charmap: %s\n' "$locale_rc" "$locale_charmap" >> "$work/locale-probes.txt"
        [ "$locale_rc" -eq 0 ] || continue
        case "$locale_charmap" in UTF-8|UTF8)
            java_locale=$locale_candidate
            printf 'Shell locale: C\nJava UTF-8 locale: %s\n' "$java_locale"
            return 0;;
        esac
    done
    printf '[ENV-LOCALE] FAIL: Java/RARS requires an available UTF-8 locale.\nChecked: ' >&2
    paste -sd ' ' "$work/locale-checked.txt" >&2
    return 2
}

prepare_java_cli_state() {
    work_abs=$(cd "$work" && pwd -P) || return 2
    java_cli_home=$work_abs/java-home
    java_prefs_user=$work_abs/java-prefs-user
    java_prefs_system=$work_abs/java-prefs-system
    prefs_factory=java.util.prefs.FileSystemPreferencesFactory
    if [ "$(uname -s)" = Darwin ]; then
        # macOS版のJDKにはFileSystemPreferences用のネイティブ処理がない場合がある．
        # CLIに限り，Java 8対応の保存処理をこの実行のフォルダーへ展開する．
        prefs_factory=CliPreferences
        mkdir "$work/cli-classes" || return 2
        for name in CliPreferences RunNode; do
            file=$work/cli-classes/$name.class
            if ! /usr/bin/base64 -D -i "tools/macos/$name.class.b64" -o "$file" || [ ! -s "$file" ]; then
                printf '[ENV-PREFS] FAIL: cannot load tools/macos/%s.class.b64\n' "$name" >&2
                return 2
            fi
        done
    fi
    # FileSystemPreferencesが使う下位ディレクトリも作り，初回作成の診断と
    # systemRootがjava.homeへフォールバックすることを防ぐ．
    mkdir -p "$java_cli_home" "$java_prefs_user/.java/.userPrefs" \
        "$java_prefs_system/.systemPrefs" || return 2
    printf 'CLI user.home: %s\nCLI Preferences userRoot: %s\nCLI Preferences systemRoot: %s\n' \
        "$java_cli_home" "$java_prefs_user" "$java_prefs_system"
}

bounded_java_cli() {
    cli_dest=$1; cli_input=$2; shift 2
    # macOSの通常のPreferencesも変更しないよう，CLIだけファイル保存方式にする．
    bounded "$cli_dest" "$cli_input" env LC_ALL="$java_locale" LANG="$java_locale" \
        "$java" -Dfile.encoding=UTF-8 -Duser.language=en -Duser.country=US \
        "-Duser.home=$java_cli_home" \
        "-Djava.util.prefs.PreferencesFactory=$prefs_factory" \
        "-Djava.util.prefs.userRoot=$java_prefs_user" \
        "-Djava.util.prefs.systemRoot=$java_prefs_system" "$@"
    cli_rc=$?
    [ "$cli_rc" -eq 0 ] || return "$cli_rc"
    if grep -E 'java\.util\.prefs|[Pp]references|BackingStoreException' "$cli_dest/stderr.txt" >/dev/null; then
        printf '[ENV-PREFS] FAIL: Java Preferences diagnostic in %s\n' "$cli_dest" >&2
        cat "$cli_dest/stderr.txt" >&2
        return 2
    fi
    return 0
}

bounded_rars_cli() {
    rars_dest=$1; rars_input=$2; heap_option=$3; shift 3
    if [ "$prefs_factory" = CliPreferences ]; then
        set -- -cp "$work/cli-classes:$cli_jar" rars.Launch "$@"
    else
        set -- -jar "$jar" "$@"
    fi
    if [ -n "$heap_option" ]; then set -- "$heap_option" "$@"; fi
    bounded_java_cli "$rars_dest" "$rars_input" "$@"
}

environment() {
    select_java_locale || return 2
    prepare_java_cli_state || return 2
    if [ -n "${JAVA:-}" ]; then java_source=JAVA; candidate=$JAVA
    elif [ -n "${JAVA_HOME:-}" ]; then java_source=JAVA_HOME; candidate=$JAVA_HOME/bin/java
    else java_source=PATH; candidate=java; fi
    java=$(absolute_file "$candidate") || {
        printf '[ENV-JAVA] FAIL: Java not found via %s: %s\n' "$java_source" "$candidate" >&2; return 2;
    }
    [ -x "$java" ] || { printf '[ENV-JAVA] FAIL: not executable: %s\n' "$java" >&2; return 2; }
    printf 'Java source: %s\nJava executable: %s\n' "$java_source" "$java"
    if ! bounded_java_cli "$work/java-version" /dev/null -version; then
        printf '[ENV-JAVA] FAIL: cannot run Java (a launcher stub is not enough)\n' >&2
        cat "$work/java-version/stderr.txt" >&2; return 2
    fi
    cat "$work/java-version/stdout.txt" "$work/java-version/stderr.txt" > "$work/java-version/banner.txt"
    cat "$work/java-version/banner.txt"
    major=$(awk -F '"' '/version "/ {split($2,a,"."); if(a[1]==1) print a[2]; else print a[1]; exit}' "$work/java-version/banner.txt")
    case "$major" in ''|*[!0-9]*) printf '[ENV-JAVA] FAIL: version not recognised\n' >&2; return 2;; esac
    [ "$major" -ge 8 ] || { printf '[ENV-JAVA] FAIL: Java 8 or later required\n' >&2; return 2; }
    if [ -n "${RARS_JAR:-}" ]; then jar_source=RARS_JAR; candidate=$RARS_JAR
    elif [ -n "${COMPSYS_TOOLS:-}" ]; then jar_source=COMPSYS_TOOLS; candidate=$COMPSYS_TOOLS/rars1_6.jar
    else jar_source=HOME; candidate=${HOME:?HOME is required}/compsys-tools/rars1_6.jar; fi
    case "$candidate" in */*) ;; *) candidate=./$candidate;; esac
    jar=$(absolute_file "$candidate") || {
        printf '[ENV-RARS] FAIL: JAR not found via %s: %s\nExpected default: %s/compsys-tools/rars1_6.jar\n' "$jar_source" "$candidate" "${HOME:-~}" >&2; return 2;
    }
    printf 'RARS source: %s\nRARS JAR: %s\n' "$jar_source" "$jar"
    if command -v shasum >/dev/null 2>&1; then actual=$(shasum -a 256 "$jar")
    elif command -v sha256sum >/dev/null 2>&1; then actual=$(sha256sum "$jar")
    else printf '[ENV-SHA] FAIL: shasum or sha256sum is required\n' >&2; return 2; fi
    actual=${actual%% *}; expected=$(cat tools/rars.sha256)
    [ "$actual" = "$expected" ] || { printf '[ENV-SHA] FAIL: expected %s; actual %s\n' "$expected" "$actual" >&2; return 2; }
    printf 'RARS v1.6 SHA-256: %s\n' "$actual"
    if [ "$prefs_factory" = CliPreferences ]; then
        # JARの絶対パスにクラスパスの区切り文字「:」が含まれてもよいようにする．
        case "$jar" in
            *:*|*/\*) cli_jar=$work/rars.jar; ln -s "$jar" "$cli_jar" || return 2;;
            *) cli_jar=$jar;;
        esac
    fi
    if ! bounded_rars_cli "$work/rars-version" /dev/null '' h ||
       ! grep '^RARS 1\.6  ' "$work/rars-version/stdout.txt" >/dev/null; then
        printf '[ENV-RARS] FAIL: cannot confirm the RARS 1.6 banner\n' >&2; return 2
    fi
    head -n 1 "$work/rars-version/stdout.txt"
    return 0
}

# 呼出しごとの独立した出力先を用い，dumpを再利用しない．
rars() {
    case_dir=$1; in_file=$2; phase=$3; shift 3
    if ! bounded_rars_cli "$case_dir" "$in_file" -Xmx128m nc me ae11 se12 mc Default sm 100000 "$@"; then
        printf '[RUN] FAIL: %s (exit %s)\n' "$case_dir" "$(cat "$case_dir/exit.txt")" >&2
        [ ! -f "$case_dir/limit.txt" ] || cat "$case_dir/limit.txt" >&2
        head -c 2048 "$case_dir/stderr.txt" >&2; return 1
    fi
    normalise "$case_dir/stdout.txt" > "$case_dir/stdout.lf"
    normalise "$case_dir/stderr.txt" > "$case_dir/stderr.lf"
    if grep -E '(^Error|^Warning|Exception|terminated due|maximum step|Invalid|nothing to dump|Error while)' "$case_dir/stderr.lf" >/dev/null; then
        printf '[RUN] FAIL: RARS diagnostic in %s\n' "$case_dir" >&2
        head -c 2048 "$case_dir/stderr.txt" >&2; return 1
    fi
    if [ "$phase" = run ] && ! grep -Fx 'Program terminated by calling exit' "$case_dir/stderr.lf" >/dev/null; then
        printf '[RUN] FAIL: normal Exit was not observed in %s\n' "$case_dir" >&2
        head -c 2048 "$case_dir/stderr.txt" >&2; return 1
    fi
    return 0
}

memory() {
    dump=$1; words=$2; target=$3
    [ -f "$dump" ] || { printf '[MEMORY] FAIL: dump missing: %s\n' "$dump" >&2; return 1; }
    normalise "$dump" > "$dump.lf"
    awk -v count="$words" '
      length($0)!=8 || $0 !~ /^[0-9a-fA-F]+$/ {bad=1}
      {v=0;for(i=1;i<=length($0);i++)v=v*16+index("0123456789abcdef",tolower(substr($0,i,1)))-1;
       if(v>=2147483648)v-=4294967296;printf "%.0f\n",v}
      END {if(NR!=count || bad)exit 1}
    ' "$dump.lf" > "$target" || { printf '[MEMORY] FAIL: malformed dump or wrong word count\n' >&2; return 1; }
}

compare_output() {
    output_id=$1; expected_file=$2; actual_file=$3
    if cmp -s "$expected_file" "$actual_file"; then
        printf '[%s] PASS stdout (%s bytes): ' "$output_id" "$(wc -c < "$actual_file" | tr -d ' ')"
        cat "$actual_file"; printf '\n'; return 0
    fi
    printf '[%s] FAIL stdout; expected bytes: ' "$output_id"
    od -An -tx1 "$expected_file"
    printf 'actual bytes: '; od -An -tx1 -N 96 "$actual_file"
    return 1
}

check() {
    [ ! -e "$work/check.hex" ] || { printf '[CHECK-MEMORY] FAIL: dump already exists\n'; return 1; }
    printf '42' > "$work/check.expected"
    printf '41\n' > "$work/check.input"
    rars "$work/check" "$work/check.input" run dump 0x10010000-0x10010004 HexText "$work/check.hex" tools/check.s || return 1
    compare_output CHECK-IO "$work/check.expected" "$work/check/stdout.lf" || return 1
    memory "$work/check.hex" 1 "$work/check.dec" || return 1
    [ "$(cat "$work/check.dec")" = 42 ] || { printf '[CHECK-MEMORY] FAIL\n'; return 1; }
    printf '[CHECK-RV32] PASS logical shift on a 32-bit register\n'
    printf '[CHECK-MEMORY] PASS post-run 0x10010000 = 42 (initial value 0)\n'
}


# Extract Basic and Code from the actual marked lines in the RARS Text Segment.
encoding() {
    listing=$prefix.segment
    [ ! -e "$listing" ] || { printf '[%s] FAIL: dump already exists\n' "$id"; return 1; }
    rars "$prefix-assemble" /dev/null assemble a dump .text SegmentWindow "$listing" "$source" || return 1
    [ -s "$listing" ] || { printf '[%s] FAIL: Text Segment dump missing\n' "$id"; return 1; }
    awk '/# observe[[:space:]]*$/ {
        sep = (count++ ? "|" : "")
        codes = codes sep $2
        basics = basics sep $3 " " $4
        print
    }
    END { if (!count || codes != words || basics != basic) exit 1 }
    ' words="$first" basic="$second" "$listing" || {
        printf '[%s] FAIL: observed Basic / Code differ\n' "$id"; return 1;
    }
    rars "$prefix-run" /dev/null run "$source" || return 1
    compare_output "$id" "$prefix.expected" "$prefix-run/stdout.lf"
}

cases() {
    group=$1; count=0
    while IFS="$(printf '\t')" read -r g id source kind first second expected; do
        [ "$g" = "$group" ] || continue
        count=$((count+1))
        prefix=$work/$id
        if [ "$expected" = - ]; then : > "$prefix.expected"
        else printf '%b' "$expected" > "$prefix.expected"; fi
        if [ "$kind" = encoding ]; then encoding || return 1; continue; fi
        awk -v mode=input -v kind="$kind" -v first="$first" -v second="$second" \
            -f tools/source.awk "$source" > "$prefix.s" || {
            printf '[%s] FAIL: input definition missing or duplicated\n' "$id"; return 1;
        }
        if [ "$id" = EX2-FIELDS ]; then
            normalise "$source" > "$prefix.original"
            cmp -s "$prefix.original" "$prefix.s" || { printf '[%s] FAIL: distributed inputs differ\n' "$id"; return 1; }
        fi
        rars "$prefix-run" /dev/null run "$prefix.s" || { printf '[%s] FAIL execution\n' "$id"; return 1; }
        compare_output "$id" "$prefix.expected" "$prefix-run/stdout.lf" || return 1
    done < tests/cases.tsv
    [ "$count" -gt 0 ] || { printf '[%s] FAIL: no cases\n' "$group"; return 1; }
}

task() {
    task_id=$1; base=$2
    src=tasks/${base}_task.s
    reference=tests/${base}.original.s
    awk -v mode=scope -f tools/source.awk "$reference" "$src"
    scope=$?
    # The source ends outside the editable region. Preserve its final newline.
    if ! tr -d '\000' < "$src" | cmp -s - "$src" || [ "$scope" -eq 2 ] || [ "$(tail -c 1 "$src" | od -An -tu1 | tr -d ' ')" != 10 ]; then
        printf '[%s-SCOPE] FAIL: markers or protected lines differ\n' "$task_id"; return 1
    fi
    printf '[%s-SCOPE] PASS\n' "$task_id"
    if [ "$scope" -eq 3 ]; then
        rars "$work/$task_id-starter" /dev/null run "$src" || return 1
        printf '[%s-STATE] UNFINISHED: TODO has no implementation\n' "$task_id"; return 1
    fi
    [ "$scope" -eq 0 ] || return 1
    cases "$task_id" || return 1
    printf '[%s] PASS\n' "$task_id"
}

environment || exit 2
case "$action" in
check) check; result=$?;;
examples) cases EX; result=$?;;
all) check && cases EX; result=$?;;
test-a) task A extract; result=$?;;
test-b) task B decode; result=$?;;
test) task A extract; a_result=$?; task B decode; b_result=$?; result=0
    [ "$a_result" -eq 0 ] && [ "$b_result" -eq 0 ] || result=1
    printf '[TEST] A=%s B=%s\n' "$a_result" "$b_result";;
gui) exec env LC_ALL="$java_locale" LANG="$java_locale" "$java" -Dfile.encoding=UTF-8 -jar "$jar";;
esac
printf 'Runner exit: %s; logs: %s\n' "$result" "$work"
exit "$result"
