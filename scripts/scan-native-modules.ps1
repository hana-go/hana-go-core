# 扫描 Hana server 产物里的原生模块，列出需要在目标平台重新编译的项。
# 用法：pwsh -File scripts/scan-native-modules.ps1 -ServerDir "C:\path\to\server"
param(
  [Parameter(Mandatory = $true)]
  [string]$ServerDir
)

$nm = Join-Path $ServerDir 'node_modules'
if (-not (Test-Path $nm)) { throw "node_modules not found: $nm" }

Write-Host "== .node binaries =="
Get-ChildItem $nm -Recurse -Filter *.node -ErrorAction SilentlyContinue |
  ForEach-Object {
    $rel = $_.FullName.Substring($nm.Length + 1)
    $parts = $rel.Split('\')
    [pscustomobject]@{
      Package = ($parts[0..([Math]::Min(1, $parts.Count - 1))] -join '/')
      File    = $rel
      MB      = [math]::Round($_.Length / 1MB, 2)
    }
  } | Sort-Object Package -Unique | Format-Table -AutoSize

Write-Host "== total size =="
$size = (Get-ChildItem $nm -Recurse -File | Measure-Object -Property Length -Sum).Sum / 1MB
$count = (Get-ChildItem $nm -Directory | Measure-Object).Count
"top-level packages: $count"
"node_modules size: {0:N1} MB" -f $size

Write-Host "== packages with install/build scripts =="
Get-ChildItem $nm -Directory -ErrorAction SilentlyContinue |
  Where-Object { $_.Name -notlike '.*' } |
  ForEach-Object {
    $pj = Join-Path $_.FullName 'package.json'
    if (Test-Path $pj) {
      $j = Get-Content $pj -Raw | ConvertFrom-Json
      if ($j.scripts.install -or $j.scripts.preinstall -or $j.gypfile) {
        [pscustomobject]@{ Package = $j.name; Install = $j.scripts.install; Gyp = [bool]$j.gypfile }
      }
    }
  } | Format-Table -AutoSize
