# Compares the C simulator with the Verilog.
# Usage: powershell -ExecutionPolicy Bypass -File scripts\run_sim_tests.ps1

$ErrorActionPreference = "Stop"
$root = Split-Path $PSScriptRoot -Parent
Set-Location $root

# find the tools
if (-not (Get-Command iverilog -ErrorAction SilentlyContinue) -and (Test-Path "C:\iverilog\bin")) {
    $env:Path = "C:\iverilog\bin;" + $env:Path
}
foreach ($t in "iverilog", "vvp", "gcc") {
    if (-not (Get-Command $t -ErrorAction SilentlyContinue)) { throw "$t not found, add it to PATH" }
}
$py = @("py", "python", "python3") | Where-Object { Get-Command $_ -ErrorAction SilentlyContinue } | Select-Object -First 1
if (-not $py) { throw "Python not found, add it to PATH" }
New-Item -ItemType Directory -Force build | Out-Null

$failures = @()
function Fail($msg) { Write-Host "  FAIL $msg" -ForegroundColor Red; $script:failures += $msg }
function Ok($msg)   { Write-Host "  ok   $msg" -ForegroundColor Green }

# build the assembler, the simulator and the testbench
Write-Host "=== build ===" -ForegroundColor Cyan
gcc -O2 -o build\assembler.exe assembler\assembler.c
if ($LASTEXITCODE -ne 0) { throw "assembler.c failed to compile" }
gcc -O2 -Wall -Wextra -o build\sim.exe sim\sim.c
if ($LASTEXITCODE -ne 0) { throw "sim.c failed to compile" }
$core = Get-ChildItem rtl\*.v | Where-Object Name -notin "top_cmoda7.v","reg_dump.v","uart_tx.v" | ForEach-Object { "rtl\$($_.Name)" }
iverilog -o build\tb_dump.vvp tb\tb_dump.v @core
if ($LASTEXITCODE -ne 0) { throw "tb_dump failed to compile" }
Ok "assembler.exe, sim.exe and tb_dump built"

# run one program on both and compare the results
function Compare-Image([string]$name, [string]$asm) {
    Write-Host "=== $name ===" -ForegroundColor Cyan
    .\build\assembler.exe $asm build\dump_prog.mem | Out-Null
    if ($LASTEXITCODE -ne 0) { Fail "$name : assembler error"; return }
    Push-Location build
    try {
        vvp tb_dump.vvp | Out-Null
        $simlog = & .\sim.exe dump_prog.mem sim_memout.txt sim_regout.txt 2>$null
        if ($LASTEXITCODE -ne 0) { Fail "$name : simulator did not halt"; return }

        # read both results in the same format
        $sr = ((Get-Content sim_regout.txt -Raw) -replace "`r","").ToLower()
        $rr = ((Get-Content rtl_regout.txt -Raw) -replace "`r","").ToLower()
        $sm = ((Get-Content sim_memout.txt -Raw) -replace "`r","").ToLower()
        $rm = ((Get-Content rtl_memout.txt -Raw) -replace "`r","").ToLower()
        if ($sr -eq $rr) { Ok "$name : all 32 registers identical" } else { Fail "$name : registers differ" }
        if ($sm -eq $rm) { Ok "$name : memory identical ($((($sm -split "`n").Count - 1)) words)" } else { Fail "$name : memory differs" }

        $stats = Get-Content rtl_stats.txt -Raw
        $rtlcyc = if ($stats -match "cycles=(\d+)") { $Matches[1] }
        $rtlled = if ($stats -match "led=([0-9a-fx]+)") { $Matches[1] }
        $rtlpc  = if ($stats -match "pc=(\d+)") { $Matches[1] }
        $simcyc = if ("$simlog" -match "predicted_rtl_cycles=(\d+)") { $Matches[1] }
        $simled = if ("$simlog" -match "LED=0x([0-9A-Fa-f]+)") { $Matches[1] }
        $simpc  = if ("$simlog" -match "final_PC=0x([0-9A-Fa-f]+)") { [Convert]::ToUInt32($Matches[1],16) }
        if ($simcyc -eq $rtlcyc) { Ok "$name : cycle count identical ($rtlcyc)" }
        else { Fail "$name : cycles C model $simcyc, RTL $rtlcyc" }
        if ($null -ne $simpc -and "$simpc" -eq "$rtlpc") { Ok "$name : PC identical ($rtlpc)" }
        else { Fail "$name : PC C model $simpc, RTL $rtlpc" }
        if ([Convert]::ToUInt32($simled,16) -eq [Convert]::ToUInt32($rtlled,16)) { Ok "$name : LED identical (0x$simled)" }
        else { Fail "$name : LED C model $simled, RTL $rtlled" }
    } finally { Pop-Location }
}

Compare-Image "selftest" assembler\selftest.asm
Compare-Image "sieve"    assembler\sieve.asm

# 8 random programs
foreach ($seed in 1..8) {
    & $py scripts\fuzz_gen.py $seed "build\random_$seed.asm" 250 | Out-Null
    Compare-Image "random $seed" "build\random_$seed.asm"
}

# final result
Write-Host ""
if ($failures.Count -eq 0) {
    Write-Host "C SIMULATOR AND RTL IDENTICAL ON ALL 10 PROGRAMS" -ForegroundColor Green
} else {
    Write-Host ("FAILED: {0}" -f ($failures -join "; ")) -ForegroundColor Red
    exit 1
}
