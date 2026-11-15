# Windows PowerShell 5.1 runner. No PowerShell 7 or additional modules required.
param([string]$Action = 'help')
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2.0
Set-Location -LiteralPath (Split-Path -Parent $PSScriptRoot)
[Environment]::CurrentDirectory = (Get-Location).Path
$Utf8 = New-Object System.Text.UTF8Encoding($false)
function Read-Text([string]$Path) { return $Utf8.GetString([IO.File]::ReadAllBytes($Path)) }
function Write-Text([string]$Path, [string]$Text) { [IO.File]::WriteAllText($Path, $Text, $Utf8) }
function LF([string]$Text) { return $Text.Replace("`r`n", "`n") }
function Say([string]$Text) { Write-Host $Text }

if ($Action -eq 'help') {
    Say @'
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
'@
    exit 0
}
if ($Action -eq 'clean') {
    if (Test-Path -LiteralPath 'build') {
        Get-ChildItem -LiteralPath 'build' -Directory -Filter 'run.*' | ForEach-Object {
            if (!(($_.Attributes -band [IO.FileAttributes]::ReparsePoint)) -and
                (Test-Path -LiteralPath (Join-Path $_.FullName '.compsys-ex04-run'))) {
                Remove-Item -LiteralPath $_.FullName -Recurse -Force
            }
        }
    }
    Say 'CLEAN: managed logs and temporary files removed; sources and tools kept'
    exit 0
}
if ($Action -notin @('check','examples','test-a','test-b','test','all','gui')) { Say "Unknown target: $Action"; exit 2 }
[IO.Directory]::CreateDirectory((Join-Path (Get-Location).Path 'build')) | Out-Null
$Work = Join-Path (Join-Path (Get-Location).Path 'build') ('run.' + [guid]::NewGuid().ToString('N'))
[IO.Directory]::CreateDirectory($Work) | Out-Null
Write-Text (Join-Path $Work '.compsys-ex04-run') ''
Say "Logs: $Work"

function Quote-Argument([string]$Value) {
    # Windows CommandLineToArgvW quoting; no shell evaluation.
    return '"' + ([regex]::Replace([regex]::Replace($Value, '(\\*)"', '$1$1\"'), '(\\+)$', '$1$1')) + '"'
}
function Bounded([string]$Directory, [string]$StdinText, [string]$Executable, [string[]]$Argv) {
    [IO.Directory]::CreateDirectory($Directory) | Out-Null
    Write-Text (Join-Path $Directory 'start.txt') ([DateTime]::UtcNow.ToString('o'))
    Write-Text (Join-Path $Directory 'argv.txt') (($Executable + "`n") + ($Argv -join "`n") + "`n")
    $psi = New-Object Diagnostics.ProcessStartInfo
    $psi.FileName = $Executable
    $psi.Arguments = (($Argv | ForEach-Object { Quote-Argument $_ }) -join ' ')
    $psi.WorkingDirectory = (Get-Location).Path
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $psi.RedirectStandardInput = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $proc = New-Object Diagnostics.Process
    $proc.StartInfo = $psi
    $outputStream = $null; $errorStream = $null; $stdoutTask = $null; $stderrTask = $null
    $started = $false; $code = 2; $limit = ''
    try {
        $outputStream = [IO.File]::Open((Join-Path $Directory 'stdout.txt'), 'CreateNew', 'Write', 'ReadWrite')
        $errorStream = [IO.File]::Open((Join-Path $Directory 'stderr.txt'), 'CreateNew', 'Write', 'ReadWrite')
        $started = $proc.Start()
        Write-Text (Join-Path $Directory 'pid.txt') ([string]$proc.Id)
        $stdoutTask = $proc.StandardOutput.BaseStream.CopyToAsync($outputStream)
        $stderrTask = $proc.StandardError.BaseStream.CopyToAsync($errorStream)
        $proc.StandardInput.Write($StdinText)
        $proc.StandardInput.Close()
        $clock = [Diagnostics.Stopwatch]::StartNew()
        while (!$proc.WaitForExit(100)) {
            if ($clock.Elapsed.TotalSeconds -ge 20) { $limit = 'wall-time limit (20 seconds)'; break }
            if ($outputStream.Length -gt 1048576 -or $errorStream.Length -gt 1048576) { $limit = 'output size limit'; break }
        }
        if ($limit) { if (!$proc.HasExited) { $proc.Kill() }; $proc.WaitForExit(); $code = 124 }
        else { $proc.WaitForExit(); $code = $proc.ExitCode }
        [void]$stdoutTask.GetAwaiter().GetResult(); [void]$stderrTask.GetAwaiter().GetResult()
        if ($outputStream.Length -ge 1048576 -or $errorStream.Length -ge 1048576) {
            $limit = 'output size limit'; $code = 124
        }
    } catch {
        Write-Text (Join-Path $Directory 'host-error.txt') $_.Exception.Message
        $code = 2
    } finally {
        if ($started -and !$proc.HasExited) { $proc.Kill(); $proc.WaitForExit() }
        if ($stdoutTask) { try { [void]$stdoutTask.GetAwaiter().GetResult() } catch {} }
        if ($stderrTask) { try { [void]$stderrTask.GetAwaiter().GetResult() } catch {} }
        if ($outputStream) { $outputStream.Dispose() }; if ($errorStream) { $errorStream.Dispose() }
        $proc.Dispose()
        if ($limit) { Write-Text (Join-Path $Directory 'limit.txt') $limit }
        Write-Text (Join-Path $Directory 'exit.txt') ([string]$code)
        Write-Text (Join-Path $Directory 'end.txt') ([DateTime]::UtcNow.ToString('o'))
    }
    return $code
}

function Resolve-Executable([string]$Candidate) {
    if (Test-Path -LiteralPath $Candidate -PathType Leaf) { return (Resolve-Path -LiteralPath $Candidate).Path }
    if ($Candidate.IndexOfAny([char[]]'\/') -ge 0) { throw "Executable not found: $Candidate" }
    $cmd = Get-Command -Name $Candidate -CommandType Application -ErrorAction Stop | Select-Object -First 1
    return $cmd.Source
}

# Windows Java normally stores Preferences in the user's registry. Use the
# Java 8 provider in tools/CliPreferences.java for CLI launches only. Its two
# compressed class files let students use a JRE without installing a compiler.
function Prepare-CliState {
    $classes = Join-Path $Work 'cli-classes'
    $userHomeDir = Join-Path $Work 'java-home'
    $userPrefs = Join-Path $Work 'java-prefs-user'
    $systemPrefs = Join-Path $Work 'java-prefs-system'
    foreach ($path in @($classes,$userHomeDir,$userPrefs,$systemPrefs)) {
        [void][IO.Directory]::CreateDirectory($path)
    }
    $payloads = @{
        'CliPreferences.class' = @'
H4sIAAAAAAAA/4VS20rDQBScY61JY7w0Wi/1br2kVRoEX6TiS7FPRUVB6GOta0mpSUm2gn+loFQU
/AA/SjxbK7ZWNLDZ7MycOTu7eXt/fgWwi20NA4TRfN09CcSVCIRXEaGGQcJ4rXxTduplr+ocX9RE
RWoYIqy20aZ0606DC0Knq6xQrkg/uCUMNkMREBaKf4hzhKHwNpTimj/2Xc+VB4SInT7n8rx/KQxE
MGrCwLCGcYJ22vSOGNZhEaBhkmC23V3fKbh1xqcIMwrJqn7Zdr+s2sep70sDM0hqmO1JddbubmIO
84ThqpAngd8QgeQAG3axSycD16vm0v2QgQksqj0uERK/lZwbGMOKUqwStu1iJ0SuX1rsDsOFMRDW
TA6q69ggJH8m+zw6lU0pbRMx6AT9KzBhyU7/c/zGtwd22CTCI4oBWKor/xyW8uRZ4XwN/DZ5dcgY
3wD2Mi2MZF4wViIr/oKJkpV4wnQLCy0sPyLVw6x3MZv3UA8hjUzHMs6zsoxmHpC669Bbv9KbnzQ+
ALj8WJ7AAgAA
'@
        'RunNode.class' = @'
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
'@
    }
    foreach ($name in $payloads.Keys) {
        $bytes = [Convert]::FromBase64String($payloads[$name])
        $inputBytes = [IO.MemoryStream]::new($bytes)
        $decoder = [IO.Compression.GZipStream]::new($inputBytes,[IO.Compression.CompressionMode]::Decompress)
        $file = [IO.File]::Open((Join-Path $classes $name),'CreateNew','Write','None')
        try { $decoder.CopyTo($file) } finally { $file.Dispose(); $decoder.Dispose(); $inputBytes.Dispose() }
    }
    $script:Classes = $classes
    $script:CliOptions = @('-Dfile.encoding=UTF-8','-Duser.language=en','-Duser.country=US',
        "-Duser.home=$userHomeDir",'-Djava.util.prefs.PreferencesFactory=CliPreferences',
        "-Djava.util.prefs.userRoot=$userPrefs","-Djava.util.prefs.systemRoot=$systemPrefs")
}

function Environment-Check {
    Prepare-CliState
    if ($env:JAVA) { $from = 'JAVA'; $candidate = $env:JAVA }
    elseif ($env:JAVA_HOME) { $from = 'JAVA_HOME'; $candidate = Join-Path $env:JAVA_HOME 'bin\java.exe' }
    else { $from = 'PATH'; $candidate = 'java.exe' }
    try { $script:Java = Resolve-Executable $candidate } catch { Say "[ENV-JAVA] FAIL via ${from}: $candidate"; return $false }
    Say "Java source: $from`nJava executable: $Java"
    $dir = Join-Path $Work 'java-version'
    if ((Bounded $dir '' $Java ($CliOptions + @('-version'))) -ne 0) { Say '[ENV-JAVA] FAIL: cannot run Java'; return $false }
    $banner = (Read-Text (Join-Path $dir 'stdout.txt')) + (Read-Text (Join-Path $dir 'stderr.txt'))
    Say $banner
    if ($banner -notmatch 'version "(1\.)?(\d+)') { Say '[ENV-JAVA] FAIL: version not recognised'; return $false }
    if ([int]$Matches[2] -lt 8) { Say '[ENV-JAVA] FAIL: Java 8 or later required'; return $false }
    $userHome = $env:USERPROFILE
    if (!$userHome) { $userHome = [Environment]::GetFolderPath('UserProfile') }
    if ($env:RARS_JAR) { $from = 'RARS_JAR'; $candidate = $env:RARS_JAR }
    elseif ($env:COMPSYS_TOOLS) { $from = 'COMPSYS_TOOLS'; $candidate = Join-Path $env:COMPSYS_TOOLS 'rars1_6.jar' }
    else { $from = 'HOME'; $candidate = Join-Path $userHome 'compsys-tools\rars1_6.jar' }
    if (!(Test-Path -LiteralPath $candidate -PathType Leaf)) {
        Say "[ENV-RARS] FAIL via ${from}: $candidate`nExpected default: $userHome\compsys-tools\rars1_6.jar"; return $false
    }
    $script:Jar = (Resolve-Path -LiteralPath $candidate).Path
    Say "RARS source: $from`nRARS JAR: $Jar"
    $actual = (Get-FileHash -LiteralPath $Jar -Algorithm SHA256).Hash.ToLowerInvariant()
    $expected = (Read-Text 'tools/rars.sha256').Trim()
    if ($actual -cne $expected) { Say "[ENV-SHA] FAIL: expected $expected; actual $actual"; return $false }
    Say "RARS v1.6 SHA-256: $actual"
    $versionDir = Join-Path $Work 'rars-version'
    $script:RarsOptions = $CliOptions + @('-Xmx128m','-cp',($Classes+[IO.Path]::PathSeparator+$Jar),'rars.Launch')
    if ((Bounded $versionDir '' $Java ($RarsOptions + @('h'))) -ne 0) { Say '[ENV-RARS] FAIL: cannot run RARS'; return $false }
    $rarsBanner = LF (Read-Text (Join-Path $versionDir 'stdout.txt'))
    if ($rarsBanner -notmatch '(?m)^RARS 1\.6  ') { Say '[ENV-RARS] FAIL: cannot confirm RARS 1.6'; return $false }
    Say ($rarsBanner.Split([char]10)[0])
    return $true
}

function Rars([string]$Directory, [string]$StdinText, [string]$Phase, [string[]]$Options) {
    $argv = $RarsOptions + @('nc','me','ae11','se12','mc','Default','sm','100000') + $Options
    $code = Bounded $Directory $StdinText $Java $argv
    $diag = LF (Read-Text (Join-Path $Directory 'stderr.txt'))
    $out = LF (Read-Text (Join-Path $Directory 'stdout.txt'))
    Write-Text (Join-Path $Directory 'stdout.lf') $out
    Write-Text (Join-Path $Directory 'stderr.lf') $diag
    if (Test-Path -LiteralPath (Join-Path $Directory 'limit.txt')) { Say (Read-Text (Join-Path $Directory 'limit.txt')) }
    if ($code -ne 0 -or $diag -match '(?m)(^Error|^Warning|Exception|[Pp]references|terminated due|maximum step|Invalid|nothing to dump|Error while)') {
        Say "[RUN] FAIL: $Directory (exit $code)`n$diag"; return $false
    }
    if ($Phase -eq 'run' -and $diag -notmatch '(?m)^Program terminated by calling exit$') {
        Say "[RUN] FAIL: normal Exit was not observed`n$diag"; return $false
    }
    return $true
}

function Read-Memory([string]$Path, [int]$Count) {
    if (!(Test-Path -LiteralPath $Path -PathType Leaf)) { throw "dump missing: $Path" }
    $text = LF (Read-Text $Path)
    $lines = $text.Split([char]10)
    if ($lines.Count -ne $Count + 1 -or $lines[-1] -cne '') { throw 'malformed dump or wrong word count' }
    $values = @()
    for ($i = 0; $i -lt $Count; $i++) {
        if ($lines[$i] -notmatch '^[0-9a-fA-F]{8}$') { throw 'malformed memory word' }
        $value = [Convert]::ToInt64($lines[$i],16)
        if ($value -ge 2147483648) { $value -= 4294967296 }
        $values += $value
    }
    return ,$values
}
function Compare-Output([string]$Id, [string]$Expected, [string]$Actual) {
    $pass = [String]::Equals($Expected,$Actual,[StringComparison]::Ordinal)
    if ($pass) { Say "[$Id] PASS stdout: $($Actual.Replace("`n",'\n'))" }
    else { Say "[$Id] FAIL stdout; expected: $($Expected.Replace("`n",'\n')); actual: $($Actual.Replace("`n",'\n'))" }
    return $pass
}
function Check {
    $dir = Join-Path $Work 'check'; $dump = Join-Path $Work 'check.hex'
    if (Test-Path -LiteralPath $dump) { Say '[CHECK-MEMORY] FAIL: dump already exists'; return $false }
    if (!(Rars $dir "41`n" 'run' @('dump','0x10010000-0x10010004','HexText',$dump,'tools/check.s'))) { return $false }
    if (!(Compare-Output 'CHECK-IO' '42' (Read-Text (Join-Path $dir 'stdout.lf')))) { return $false }
    try { $values = Read-Memory $dump 1 } catch { Say "[CHECK-MEMORY] FAIL: $_"; return $false }
    if ($values[0] -ne 42) { Say '[CHECK-MEMORY] FAIL'; return $false }
    Say '[CHECK-RV32] PASS logical shift on a 32-bit register'
    Say '[CHECK-MEMORY] PASS post-run 0x10010000 = 42 (initial value 0)'
    return $true
}


$Cases = @((LF (Read-Text 'tests/cases.tsv')).Split([char]10) | Where-Object { $_ -and !$_.StartsWith('#') } | ForEach-Object {
    $f = $_.Split([char]9)
    if ($f.Count -ne 7) { throw 'Malformed test data' }
    [pscustomobject]@{Group=$f[0]; Id=$f[1]; Source=$f[2]; Kind=$f[3]; First=$f[4]; Second=$f[5]; Expected=$f[6]}
})

function Test-Encoding($Case, [string]$Prefix) {
    $listing = $Prefix+'.segment'
    if (Test-Path -LiteralPath $listing) { Say "[$($Case.Id)] FAIL: dump already exists"; return $false }
    if (!(Rars ($Prefix+'-assemble') '' 'assemble' @('a','dump','.text','SegmentWindow',$listing,$Case.Source))) { return $false }
    if (!(Test-Path -LiteralPath $listing -PathType Leaf)) { Say "[$($Case.Id)] FAIL: Text Segment dump missing"; return $false }
    $codes = @(); $basic = @()
    foreach ($line in (LF (Read-Text $listing)).Split([char]10)) {
        if ($line -cnotmatch '# observe\s*$') { continue }
        Say $line
        if ($line -cnotmatch '^\S+\s+(0x[0-9a-f]{8})\s+(\S+\s+\S+)\s+[0-9]+\s+') { return $false }
        $codes += $Matches[1]; $basic += $Matches[2]
    }
    if (!$codes.Count -or ($codes -join '|') -cne $Case.First -or ($basic -join '|') -cne $Case.Second) {
        Say "[$($Case.Id)] FAIL: observed Basic / Code differ"; return $false
    }
    if (!(Rars ($Prefix+'-run') '' 'run' @($Case.Source))) { return $false }
    return (Compare-Output $Case.Id '' (Read-Text (Join-Path ($Prefix+'-run') 'stdout.lf')))
}

function Cases-Run([string]$Group) {
    $selected = @($Cases | Where-Object { $_.Group -ceq $Group })
    if (!$selected.Count) { Say "[$Group] FAIL: no cases"; return $false }
    foreach ($case in $selected) {
        $prefix = Join-Path $Work $case.Id
        if ($case.Kind -ceq 'encoding') {
            if (!(Test-Encoding $case $prefix)) { return $false }
            continue
        }
        $original = LF (Read-Text $case.Source)
        $lines = $original.Split([char]10)
        $inputs = @{}
        if ($case.Kind -ceq 'pair') { $inputs['r_inst'] = $case.First; $inputs['i_inst'] = $case.Second }
        elseif ($case.Kind -ceq 'word') { $inputs['inst_word'] = $case.First }
        else { throw "Unknown input kind: $($case.Kind)" }
        $seen = @{}
        for ($i=0; $i -lt $lines.Count; $i++) {
            if ($lines[$i] -cnotmatch '^(r_inst|i_inst|inst_word): \.word 0x[0-9a-fA-F]+$') { continue }
            $label = $Matches[1]
            if (!$inputs.ContainsKey($label)) { continue }
            if ($seen.ContainsKey($label)) { throw "Duplicate input definition: $label" }
            $seen[$label] = $true
            $lines[$i] = $label + ': .word ' + $inputs[$label]
        }
        if ($seen.Count -ne $inputs.Count) { throw "Missing input definition: $($case.Id)" }
        $copy = $lines -join "`n"
        if ($case.Id -ceq 'EX2-FIELDS' -and $copy -cne $original) { Say "[$($case.Id)] FAIL: distributed inputs differ"; return $false }
        Write-Text ($prefix+'.s') $copy
        if (!(Rars ($prefix+'-run') '' 'run' @(($prefix+'.s')))) { Say "[$($case.Id)] FAIL execution"; return $false }
        $expected = $case.Expected.Replace('\n',"`n")
        if (!(Compare-Output $case.Id $expected (Read-Text (Join-Path ($prefix+'-run') 'stdout.lf')))) { return $false }
    }
    return $true
}

function Parse-Region([string]$Text) {
    if ($Text.IndexOf([char]0) -ge 0) { throw 'NUL in assembly source' }
    $stage = 0; $outer = New-Object Text.StringBuilder; $body = $false
    foreach ($line in (LF $Text).Split([char]10)) {
        if ($line -ceq '# BEGIN TODO') {
            if ($stage -ne 0) { throw 'marker order or duplication' }
            $stage = 1
        } elseif ($line -ceq '# END TODO') {
            if ($stage -ne 1) { throw 'marker order or duplication' }
            $stage = 2
        } elseif ($stage -eq 1) {
            if (($line -split '#',2)[0].Trim()) { $body = $true }
            continue
        }
        [void]$outer.AppendLine($line)
    }
    if ($stage -ne 2) { throw 'missing marker' }
    return [pscustomobject]@{Outer=$outer.ToString(); HasBody=$body}
}

function Test-Task([string]$Group, [string]$Base) {
    $src = "tasks/${Base}_task.s"
    try {
        $original = Parse-Region (Read-Text "tests/$Base.original.s")
        $student = Parse-Region (Read-Text $src)
        if (![String]::Equals($original.Outer,$student.Outer,[StringComparison]::Ordinal)) { throw 'protected lines differ' }
    } catch { Say "[$Group-SCOPE] FAIL: $_"; return $false }
    Say "[$Group-SCOPE] PASS"
    if (!$student.HasBody) {
        if (!(Rars (Join-Path $Work "$Group-starter") '' 'run' @($src))) { return $false }
        Say "[$Group-STATE] UNFINISHED: TODO has no implementation"; return $false
    }
    if (!(Cases-Run $Group)) { return $false }
    Say "[$Group] PASS"
    return $true
}

try {
    if (!(Environment-Check)) { exit 2 }
    switch ($Action) {
        'check' { $pass = Check }
        'examples' { $pass = Cases-Run 'EX' }
        'all' { $pass = Check; if ($pass) { $pass = Cases-Run 'EX' } }
        'test-a' { $pass = Test-Task 'A' 'extract' }
        'test-b' { $pass = Test-Task 'B' 'decode' }
        'test' { $aPass = Test-Task 'A' 'extract'; $bPass = Test-Task 'B' 'decode'; $pass = $aPass -and $bPass; Say "[TEST] A=$aPass B=$bPass (True=PASS, False=FAIL/UNFINISHED)" }
        'gui' { & $Java '-Dfile.encoding=UTF-8' '-jar' $Jar; exit $LASTEXITCODE }
    }
    $result = if ($pass) { 0 } else { 1 }
    Say "Runner exit: $result; logs: $Work"
    exit $result
} catch { Say "[HOST] FAIL: $_"; exit 2 }
