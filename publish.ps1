# Публикация обновления в публичный канал github.com/deepkorochka/ITop-Track-releases по SSH.
# Исходники лежат отдельно, в приватном репозитории deepkorochka/ITop-Track.
# Использование:  .\publish.ps1 -Message "release 1.1"
param(
    [string]$Message = "release"
)

$ErrorActionPreference = "Stop"

$git = "C:\Program Files\Git\cmd\git.exe"
if (-not (Test-Path $git)) { $git = "git" }

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$planner = Split-Path -Parent $root

$versionFile = Join-Path $root "version.json"
if (-not (Test-Path $versionFile)) { throw "Нет version.json" }
$version = Get-Content $versionFile -Raw | ConvertFrom-Json

$apkName = "ITop-Track-$($version.versionName).apk"
$built = Join-Path $planner "app\build\outputs\apk\debug\app-debug.apk"
if (-not (Test-Path $built)) {
    throw "Нет $built — сначала соберите: .\gradlew.bat assembleDebug"
}

Copy-Item $built (Join-Path $root $apkName) -Force
Write-Host "APK: $apkName ($([math]::Round((Get-Item (Join-Path $root $apkName)).Length / 1MB, 2)) МБ)"

Set-Location $root

if (-not (Test-Path (Join-Path $root ".git"))) {
    & $git init -b main | Out-Null
    & $git remote add origin "git@github.com:deepkorochka/ITop-Track-releases.git"
}

# Прошлые версии не храним: в канале должен лежать только текущий APK,
# чтобы старую сборку нельзя было скачать и поставить.
Get-ChildItem $root -Filter "ITop-Track-*.apk" |
    Where-Object { $_.Name -ne $apkName } |
    ForEach-Object {
        & $git rm --cached --ignore-unmatch --quiet $_.Name 2>$null | Out-Null
        Remove-Item $_.FullName -Force
        Write-Host "Удалён старый APK: $($_.Name)"
    }

& $git add -A
$changes = (& $git status --porcelain) -join "`n"
if ($changes.Trim().Length -gt 0) {
    & $git -c user.name="ITop-Track" -c user.email="deepkorochka@users.noreply.github.com" `
        commit -m "$Message (v$($version.versionName))" | Out-Null
} else {
    Write-Host "Изменений нет — коммит не нужен."
}

& $git push -u origin main

# jsDelivr держит файлы ветки в кэше до 12 часов — сбрасываем, иначе телефон
# увидит старый version.json или старый APK.
$purge = "https://purge.jsdelivr.net/gh/deepkorochka/ITop-Track-releases@main"
foreach ($file in @("version.json", $apkName)) {
    try {
        Invoke-RestMethod -Uri "$purge/$file" -TimeoutSec 25 | Out-Null
        Write-Host "Кэш jsDelivr сброшен: $file"
    } catch {
        Write-Host "jsDelivr purge не ответил для $file : $($_.Exception.Message)"
    }
}

Write-Host "Готово. Проверка версии идёт при каждом открытии приложения."
