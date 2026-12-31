# Runs all the testbenches.
# Usage: powershell -ExecutionPolicy Bypass -File scripts\run_all.ps1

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
New-Item -ItemType Directory -Force build | Out-Null

# build the assembler and assemble the programs
Write-Host "=== assembler ===" -ForegroundColor Cyan
gcc -O2 -o build\assembler.exe assembler\assembler.c
if ($LASTEXITCODE -ne 0) { throw "assembler.c failed to compile" }
foreach ($p in "selftest", "sieve") {
    .\build\assembler.exe assembler\$p.asm "$p.mem" | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "assembling $p.asm failed" }
    Copy-Item "$p.mem" build\ -Force
}
Write-Host "selftest.mem and sieve.mem written"

# each testbench and the files it needs
$core  = Get-ChildItem rtl\*.v | Where-Object Name -notin "top_cmoda7.v","reg_dump.v","uart_tx.v" | ForEach-Object { "rtl\$($_.Name)" }
$board = @("rtl\top_cmoda7.v", "rtl\reg_dump.v", "rtl\uart_tx.v")
$benches = [ordered]@{
    "tb_parts"       = @("tb\tb_parts.v",      "rtl\parts.v")
    "tb_alu"         = @("tb\tb_alu.v",        "rtl\alu.v")
    "tb_mul"         = @("tb\tb_mul.v",        "rtl\mul.v")
    "tb_regfile"     = @("tb\tb_regfile.v",    "rtl\regfile.v")
    "tb_immgen"      = @("tb\tb_immgen.v",     "rtl\immgen.v")
    "tb_instrdec"    = @("tb\tb_instrdec.v",   "rtl\instrdec.v")
    "tb_aludec"      = @("tb\tb_aludec.v",     "rtl\aludec.v")
    "tb_mainfsm"     = @("tb\tb_mainfsm.v",    "rtl\mainfsm.v")
    "tb_controller"  = @("tb\tb_controller.v", "rtl\controller.v", "rtl\mainfsm.v", "rtl\instrdec.v", "rtl\aludec.v")
    "tb_memory"      = @("tb\tb_memory.v",     "rtl\memory.v")
    "tb_selftest"    = @("tb\tb_selftest.v")   + $core
    "tb_sieve"       = @("tb\tb_sieve.v")      + $core
    "tb_uart_tx"     = @("tb\tb_uart_tx.v",    "rtl\uart_tx.v")
    "tb_reg_dump"    = @("tb\tb_reg_dump.v",   "rtl\reg_dump.v", "rtl\uart_tx.v")
    "tb_uart_dump"   = @("tb\tb_uart_dump.v")  + $board + $core
    "tb_cmoda7_pins" = @("tb\tb_cmoda7_pins.v") + $board + $core
}

# compile and run each testbench
$failed = @(); $checks = 0
foreach ($name in $benches.Keys) {
    Write-Host ""
    Write-Host "=== $name ===" -ForegroundColor Cyan
    iverilog -o "build\$name.vvp" @($benches[$name])
    if ($LASTEXITCODE -ne 0) { $failed += $name; continue }
    Push-Location build
    $log = vvp "$name.vvp"
    Pop-Location
    $log | Write-Host
    if (($log | Select-String "\*\*\* $name PASSED \*\*\*").Count -eq 0) { $failed += $name }
    $m = $log | Select-String "(\d+) checks" | Select-Object -Last 1
    if ($m) { $checks += [int]$m.Matches[0].Groups[1].Value }
}

# final result
Write-Host ""
if ($failed.Count -eq 0) {
    Write-Host ("ALL {0} TESTBENCHES PASSED ({1:N0} checks)" -f $benches.Count, $checks) -ForegroundColor Green
} else {
    Write-Host ("FAILED: {0}" -f ($failed -join ", ")) -ForegroundColor Red
    exit 1
}
