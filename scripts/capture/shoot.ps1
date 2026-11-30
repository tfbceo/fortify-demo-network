# Screenshot page sections at exact viewport widths through Chrome's DevTools protocol.
#
#   powershell -File scripts\capture\shoot.ps1 -Jobs scripts\capture\jobs-spacing.txt -OutDir <folder>
#
# Jobs file: one section per line, "<name> <url> <css selector> [padding px]".
# Each section is captured at desktop 1440, tablet 820 and phone 390 (mobile
# emulation) as <name>-1desktop.png, <name>-2tablet.png and <name>-3phone.png,
# cropped to the element's box (plus padding). See README.md in this folder for
# why it works this way.
param(
	[Parameter(Mandatory = $true)][string]$Jobs,
	[Parameter(Mandatory = $true)][string]$OutDir,
	[int]$Port = 9333,
	[string]$Chrome = 'C:\Program Files\Google\Chrome\Application\chrome.exe'
)
$ErrorActionPreference = 'Stop'
if (-not (Test-Path $Chrome)) { throw "Chrome not found at $Chrome; pass -Chrome <path to chrome.exe or msedge.exe>." }
$profileDir = Join-Path $env:TEMP 'fortify-capture-profile'
New-Item -ItemType Directory -Force $OutDir | Out-Null

$proc = Start-Process -FilePath $Chrome -PassThru -ArgumentList @(
	'--headless=new', '--disable-gpu', '--hide-scrollbars', "--remote-debugging-port=$Port",
	"--user-data-dir=$profileDir", '--no-first-run', '--no-default-browser-check', 'about:blank'
)
try {
	$target = $null
	for ($i = 0; $i -lt 40 -and -not $target; $i++) {
		Start-Sleep -Milliseconds 250
		try { $target = (Invoke-RestMethod "http://127.0.0.1:$Port/json/list") | Where-Object { $_.type -eq 'page' } | Select-Object -First 1 } catch {}
	}
	if (-not $target) { throw 'Chrome did not start' }

	$ws = New-Object System.Net.WebSockets.ClientWebSocket
	$ws.ConnectAsync([Uri]$target.webSocketDebuggerUrl, [Threading.CancellationToken]::None).Wait()
	$script:id = 0

	# Send one DevTools command and wait for its reply (events in between are ignored).
	function Send-Cdp([string]$method, $params = @{}) {
		$script:id++
		$myId = $script:id
		$json = @{ id = $myId; method = $method; params = $params } | ConvertTo-Json -Depth 10 -Compress
		$bytes = [Text.Encoding]::UTF8.GetBytes($json)
		$ws.SendAsync([ArraySegment[byte]]$bytes, 'Text', $true, [Threading.CancellationToken]::None).Wait()
		while ($true) {
			$ms = New-Object IO.MemoryStream
			$buf = New-Object byte[] 65536
			do {
				$r = $ws.ReceiveAsync([ArraySegment[byte]]$buf, [Threading.CancellationToken]::None).Result
				$ms.Write($buf, 0, $r.Count)
			} while (-not $r.EndOfMessage)
			$msg = [Text.Encoding]::UTF8.GetString($ms.ToArray()) | ConvertFrom-Json
			if ($msg.id -eq $myId) {
				if ($msg.error) { throw "$method failed: $($msg.error.message)" }
				return $msg.result
			}
		}
	}

	Send-Cdp 'Page.enable' | Out-Null
	# Headless Chrome will not size its window below about 500 px, so widths are emulated instead.
	$widths = @(@{ w = 1440; h = 900; label = '1desktop'; mobile = $false }, @{ w = 820; h = 1180; label = '2tablet'; mobile = $false }, @{ w = 390; h = 844; label = '3phone'; mobile = $true })

	foreach ($line in Get-Content $Jobs) {
		if (-not $line.Trim() -or $line.Trim().StartsWith('#')) { continue }
		$parts = $line.Trim() -split '\s+'
		$name = $parts[0]; $url = $parts[1]; $sel = $parts[2]
		$pad = if ($parts.Count -gt 3) { [int]$parts[3] } else { 0 }
		foreach ($v in $widths) {
			Send-Cdp 'Emulation.setDeviceMetricsOverride' @{ width = $v.w; height = $v.h; deviceScaleFactor = 1; mobile = $v.mobile } | Out-Null
			Send-Cdp 'Page.navigate' @{ url = $url } | Out-Null
			for ($i = 0; $i -lt 60; $i++) {
				Start-Sleep -Milliseconds 250
				$st = Send-Cdp 'Runtime.evaluate' @{ expression = 'document.readyState'; returnByValue = $true }
				if ($st.result.value -eq 'complete') { break }
			}
			Send-Cdp 'Runtime.evaluate' @{ expression = 'document.fonts.ready.then(() => true)'; awaitPromise = $true; returnByValue = $true } | Out-Null
			# Elementor lazy-loads background images: a section shows none until its
			# IntersectionObserver adds e-lazyloaded on scroll, which never happens in a
			# capture that does not scroll. Add the class, as a visitor's scroll would.
			$lazy = "(async () => { document.querySelectorAll('.e-con.e-parent').forEach(s => s.classList.add('e-lazyloaded')); await new Promise(r => setTimeout(r, 500)); return true; })()"
			Send-Cdp 'Runtime.evaluate' @{ expression = $lazy; awaitPromise = $true; returnByValue = $true } | Out-Null
			Start-Sleep -Milliseconds 800
			$expr = "(() => { const e = document.querySelector('$sel'); if (!e) return null; const b = e.getBoundingClientRect(); return { y: Math.max(0, b.top + scrollY - $pad), w: document.documentElement.clientWidth, h: b.height + 2 * $pad, sw: document.documentElement.scrollWidth }; })()"
			$rect = (Send-Cdp 'Runtime.evaluate' @{ expression = $expr; returnByValue = $true }).result.value
			if (-not $rect) { Write-Output "MISSING $name $($v.label) ($sel)"; continue }
			$shot = Send-Cdp 'Page.captureScreenshot' @{ format = 'png'; captureBeyondViewport = $true; clip = @{ x = 0; y = $rect.y; width = $rect.w; height = $rect.h; scale = 1 } }
			$file = Join-Path $OutDir "$name-$($v.label).png"
			[IO.File]::WriteAllBytes($file, [Convert]::FromBase64String($shot.data))
			$overflow = if ($rect.sw -gt $rect.w) { " OVERFLOW scrollWidth=$($rect.sw)" } else { '' }
			Write-Output ("ok {0}-{1} {2}x{3}{4}" -f $name, $v.label, [int]$rect.w, [int]$rect.h, $overflow)
		}
	}
	$ws.Dispose()
}
finally {
	Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue
	Get-CimInstance Win32_Process -Filter "Name='chrome.exe' OR Name='msedge.exe'" | Where-Object { $_.CommandLine -like "*fortify-capture-profile*" } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
}
