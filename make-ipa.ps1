# Готовит Ritm.ipa для установки через Sideloadly: скачивает последнюю сборку с GitHub и вшивает в неё ключ ИИ.
# Ключ хранится только на этом компьютере (C:\Users\Public\RitmKey\ai-key.txt) и в телефоне — не в GitHub.
# Запуск из cmd:  powershell -ExecutionPolicy Bypass -File "C:\Users\Public\Ritm\make-ipa.ps1"
# Свой .ipa вместо скачивания:  ... make-ipa.ps1 -Ipa "C:\путь\Ritm.ipa"
param([string]$Ipa = '')
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$keyDir = 'C:\Users\Public\RitmKey'
$keyFile = Join-Path $keyDir 'ai-key.txt'
$out = 'C:\Users\Public\Ritm.ipa'
$url = 'https://github.com/oleksejtoderika-source/Ritm/releases/latest/download/Ritm.ipa'

# 1. Ключ: берём сохранённый или спрашиваем один раз
$key = ''
if (Test-Path $keyFile) { $key = (Get-Content $keyFile -Raw).Trim() }
if ($key -notmatch '^sk-ant-[\w-]{20,}$') {
  Write-Host ''
  Write-Host 'Вставь ключ Anthropic (начинается с sk-ant-) и нажми Enter.' -ForegroundColor Cyan
  Write-Host 'Он сохранится только на этом компьютере и в телефоне.' -ForegroundColor DarkGray
  $sec = Read-Host -AsSecureString 'Ключ'
  $key = [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec)).Trim()
  if ($key -notmatch '^sk-ant-[\w-]{20,}$') { Write-Host 'Это не похоже на ключ Anthropic. Запусти скрипт ещё раз.' -ForegroundColor Red; exit 1 }
  New-Item -ItemType Directory -Force $keyDir | Out-Null
  Set-Content -Path $keyFile -Value $key -Encoding ascii -NoNewline
}

# 2. Сборка: скачиваем последнюю с GitHub или берём указанный файл
$src = Join-Path $env:TEMP 'Ritm-download.ipa'
if ($Ipa) {
  Copy-Item -LiteralPath $Ipa -Destination $src -Force
} else {
  Write-Host 'Скачиваю последнюю сборку с GitHub...' -ForegroundColor Cyan
  try { Invoke-WebRequest -Uri $url -OutFile $src -UseBasicParsing }
  catch { Write-Host 'Не получилось скачать Ritm.ipa. Репозиторий открыт и сборка в Actions закончилась?' -ForegroundColor Red; exit 1 }
}

# 3. Вшиваем ключ: файл public/ai-key.js внутри приложения
$zip = [IO.Compression.ZipFile]::Open($src, 'Update')
try {
  $app = ($zip.Entries | Where-Object { $_.FullName -match '^Payload/[^/]+\.app/public/index\.html$' } | Select-Object -First 1)
  if (-not $app) { throw 'В .ipa не найдено приложение (Payload/*.app/public/index.html).' }
  $path = $app.FullName -replace 'index\.html$', 'ai-key.js'
  $old = $zip.GetEntry($path); if ($old) { $old.Delete() }
  $w = New-Object IO.StreamWriter($zip.CreateEntry($path).Open(), (New-Object Text.UTF8Encoding($false)))
  $w.Write('window.RITM_AI_KEY = ' + ($key | ConvertTo-Json) + ';')
  $w.Dispose()
  $build = 'неизвестно'
  $bj = $zip.GetEntry(($app.FullName -replace 'index\.html$', 'build.json'))
  if ($bj) { $r = New-Object IO.StreamReader($bj.Open()); $build = (($r.ReadToEnd() | ConvertFrom-Json).version); $r.Dispose() }
} finally { $zip.Dispose() }

Move-Item -LiteralPath $src -Destination $out -Force
Write-Host ''
Write-Host "Готово: $out" -ForegroundColor Green
Write-Host "Сборка: $build" -ForegroundColor Yellow
Write-Host 'Подключи iPhone, открой Sideloadly, выбери этот файл и нажми Start. Старое приложение не удаляй.' -ForegroundColor Green
