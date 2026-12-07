# Screenshot pages or page sections at exact viewport widths through Chrome's DevTools protocol.
#
#   powershell -File scripts\capture\shoot.ps1 -Jobs scripts\capture\jobs-spacing.txt -OutDir <folder>
#
# Jobs file: one capture per line,
#   <name> <url> <css selector | viewport> [padding px] [option=value ...]
# Options:
#   user=<login>     sign in as this existing user first (a session made through
#                    scripts/wp by session.php; no password involved, ended after the run)
#   widths=1440,390  only these of 1440 (desktop), 820 (tablet), 390 (phone); default all three
#   steps=<file>     run the steps in this file (path relative to the jobs file) after the
#                    page loads and before the capture, for each width; see README.md
#   crop=x,y,w,h     with "viewport": capture only this box, in CSS pixels from the top left
#   fit=1            with a selector: crop to the element's width too, not the page's
# A selector of "viewport" captures what is on screen (1440 x 900, 820 x 1180 or 390 x 844);
# otherwise the element's box (plus padding) is cropped from the full page.
# Files: <name>-1desktop.png, <name>-2tablet.png, <name>-3phone.png.
# -Scale sets the pixel density (default 2, so a 1440 px wide capture is 2880 px).
param(
	[Parameter(Mandatory = $true)][string]$Jobs,
	[Parameter(Mandatory = $true)][string]$OutDir,
	[int]$Port = 9333,
	[ValidateRange(1, 3)][int]$Scale = 2,
	[string]$Chrome = 'C:\Program Files\Google\Chrome\Application\chrome.exe',
	[string]$Bash = 'C:\Program Files\Git\bin\bash.exe'
)
$ErrorActionPreference = 'Stop'
if (-not (Test-Path $Chrome)) { throw "Chrome not found at $Chrome; pass -Chrome <path to chrome.exe or msedge.exe>." }
$repo = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$jobsDir = Split-Path -Parent (Resolve-Path $Jobs).Path
$profileDir = Join-Path $env:TEMP 'fortify-capture-profile'
New-Item -ItemType Directory -Force $OutDir | Out-Null

# scripts/wp is a bash script (Git Bash). Not "bash" from PATH: on Windows that can be WSL's.
function Invoke-Wp([string[]]$wpArgs) {
	if (-not (Test-Path $Bash)) { throw "Git Bash not found at $Bash; pass -Bash <path to Git's bash.exe>." }
	Push-Location $repo
	try {
		$out = & $Bash 'scripts/wp' @wpArgs
		if ($LASTEXITCODE -ne 0) { throw "scripts/wp $($wpArgs -join ' ') failed" }
		return ($out -join "`n")
	}
	finally { Pop-Location }
}

$sessions = @{}   # login -> token, ended in finally
$script:sessionCookies = @{}   # login -> cookies for that session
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
			# A page dialog (Elementor's "leave page?" on the next navigation) would block the page:
			# accept it and say so. Sent without waiting; its reply is skipped like any other message.
			if ($msg.method -eq 'Page.javascriptDialogOpening') {
				Write-Host "  dialog accepted: $($msg.params.type) '$($msg.params.message)'"
				$script:id++
				$dj = @{ id = $script:id; method = 'Page.handleJavaScriptDialog'; params = @{ accept = $true } } | ConvertTo-Json -Compress
				$db = [Text.Encoding]::UTF8.GetBytes($dj)
				$ws.SendAsync([ArraySegment[byte]]$db, 'Text', $true, [Threading.CancellationToken]::None).Wait()
				continue
			}
			if ($msg.id -eq $myId) {
				if ($msg.error) { throw "$method failed: $($msg.error.message)" }
				return $msg.result
			}
		}
	}

	function Invoke-Js([string]$expr) {
		$r = Send-Cdp 'Runtime.evaluate' @{ expression = $expr; awaitPromise = $true; returnByValue = $true }
		if ($r.exceptionDetails) { throw "script error: $($r.exceptionDetails.exception.description)" }
		return $r.result.value
	}

	# A selector "preview|<css>" looks inside Elementor's editor preview iframe.
	# Returns JS that finds the element and its centre in top-page coordinates.
	function Get-FindJs([string]$sel) {
		$inPreview = $sel.StartsWith('preview|')
		$css = if ($inPreview) { $sel.Substring(8) } else { $sel }
		$cssJs = $css | ConvertTo-Json -Compress
		if ($inPreview) {
			return "(() => { const f = document.getElementById('elementor-preview-iframe'); if (!f || !f.contentDocument) return null; const e = f.contentDocument.querySelector($cssJs); if (!e) return null; e.scrollIntoView({block: 'center'}); const o = f.getBoundingClientRect(), b = e.getBoundingClientRect(); return { x: o.left + b.left + b.width / 2, y: o.top + b.top + Math.min(b.height / 2, 20) }; })()"
		}
		return "(() => { const e = document.querySelector($cssJs); if (!e) return null; e.scrollIntoView({block: 'center'}); const b = e.getBoundingClientRect(); return { x: b.left + b.width / 2, y: b.top + Math.min(b.height / 2, 20) }; })()"
	}

	function Wait-For([string]$sel, [int]$seconds = 60) {
		$js = Get-FindJs $sel
		for ($i = 0; $i -lt $seconds * 4; $i++) {
			$pos = Invoke-Js $js
			if ($pos) { return $pos }
			Start-Sleep -Milliseconds 250
		}
		throw "timed out waiting for $sel"
	}

	function Send-Key([string]$key) {
		$codes = @{ Enter = 13; Tab = 9; Escape = 27 }
		if (-not $codes.ContainsKey($key)) { throw "unknown key $key (Enter, Tab, Escape)" }
		$text = if ($key -eq 'Enter') { "`r" } else { '' }
		Send-Cdp 'Input.dispatchKeyEvent' @{ type = 'keyDown'; key = $key; code = $key; windowsVirtualKeyCode = $codes[$key]; text = $text } | Out-Null
		Send-Cdp 'Input.dispatchKeyEvent' @{ type = 'keyUp'; key = $key; code = $key; windowsVirtualKeyCode = $codes[$key] } | Out-Null
	}

	# Steps file: one per line; blank lines and # comments skipped.
	#   waitfor <selector>   click <selector>   type <text>   key Enter|Tab|Escape
	#   wait <ms>            js <expression>    (a promise is awaited)
	# Put the text of "type" in double quotes to keep leading or trailing spaces.
	function Invoke-Steps([string]$file) {
		foreach ($raw in Get-Content $file) {
			$l = $raw.Trim()
			if (-not $l -or $l.StartsWith('#')) { continue }
			$verb, $rest = $l -split '\s+', 2
			switch ($verb) {
				'waitfor' { Wait-For $rest | Out-Null }
				'click' {
					$p = Wait-For $rest 30
					Start-Sleep -Milliseconds 300
					$p = Invoke-Js (Get-FindJs $rest)   # position after scrolling into view
					foreach ($t in 'mouseMoved', 'mousePressed', 'mouseReleased') {
						Send-Cdp 'Input.dispatchMouseEvent' @{ type = $t; x = $p.x; y = $p.y; button = 'left'; clickCount = 1 } | Out-Null
					}
				}
				'type' {
					$text = if ($rest -match '^"(.*)"$') { $Matches[1] } else { $rest }
					Send-Cdp 'Input.insertText' @{ text = $text } | Out-Null
				}
				'key' { Send-Key $rest }
				'wait' { Start-Sleep -Milliseconds ([int]$rest) }
				'js' { Invoke-Js $rest | Out-Null }
				default { throw "unknown step '$verb' in $file" }
			}
		}
	}

	function Start-Session([string]$login, [string]$url) {
		# One session per user per run; its cookies are set again for each job (each job clears them).
		if (-not $sessions.ContainsKey($login)) {
			$s = (Invoke-Wp @('eval-file', 'scripts/capture/session.php', 'create', $login, '30')) | ConvertFrom-Json
			$sessions[$login] = $s.token
			$script:sessionCookies[$login] = $s.cookies
		}
		$origin = ([Uri]$url).GetLeftPart('Authority')
		foreach ($c in $script:sessionCookies[$login]) {
			Send-Cdp 'Network.setCookie' @{ name = $c.name; value = $c.value; url = $origin; path = $c.path; httpOnly = $true } | Out-Null
		}
	}

	Send-Cdp 'Page.enable' | Out-Null
	Send-Cdp 'Network.enable' | Out-Null
	# capture-hide.css (screen clutter such as Elementor's "What's New" count) on every page.
	$hideCss = ConvertTo-Json -InputObject ([string](Get-Content -Raw (Join-Path $PSScriptRoot 'capture-hide.css')))
	$hideJs = "(() => { const add = () => { if (document.getElementById('fx-capture-hide')) return; const s = document.createElement('style'); s.id = 'fx-capture-hide'; s.textContent = $hideCss; (document.head || document.documentElement).appendChild(s); }; if (document.documentElement) add(); document.addEventListener('DOMContentLoaded', add); })();"
	Send-Cdp 'Page.addScriptToEvaluateOnNewDocument' @{ source = $hideJs } | Out-Null
	# Headless Chrome will not size its window below about 500 px, so widths are emulated instead.
	$allWidths = @(@{ w = 1440; h = 900; label = '1desktop'; mobile = $false }, @{ w = 820; h = 1180; label = '2tablet'; mobile = $false }, @{ w = 390; h = 844; label = '3phone'; mobile = $true })

	foreach ($line in Get-Content $Jobs) {
		if (-not $line.Trim() -or $line.Trim().StartsWith('#')) { continue }
		$parts = @($line.Trim() -split '\s+')
		$name = $parts[0]; $url = $parts[1]; $sel = $parts[2]
		$pad = 0; $opt = @{}
		foreach ($p in ($parts | Select-Object -Skip 3)) {
			if ($p -match '^(\w+)=(.*)$') { $opt[$Matches[1]] = $Matches[2] } else { $pad = [int]$p }
		}
		# One user per browser profile at a time: a job without user= is signed out.
		Send-Cdp 'Network.clearBrowserCookies' | Out-Null
		if ($opt.user) { Start-Session $opt.user $url }
		$widths = $allWidths
		if ($opt.widths) { $want = $opt.widths -split ','; $widths = $allWidths | Where-Object { $want -contains "$($_.w)" } }
		$steps = if (-not $opt.steps) { $null } elseif ([IO.Path]::IsPathRooted($opt.steps)) { $opt.steps } else { Join-Path $jobsDir $opt.steps }

		foreach ($v in $widths) {
			Send-Cdp 'Emulation.setDeviceMetricsOverride' @{ width = $v.w; height = $v.h; deviceScaleFactor = $Scale; mobile = $v.mobile } | Out-Null
			Send-Cdp 'Page.navigate' @{ url = $url } | Out-Null
			for ($i = 0; $i -lt 120; $i++) {
				Start-Sleep -Milliseconds 250
				$st = Send-Cdp 'Runtime.evaluate' @{ expression = 'document.readyState'; returnByValue = $true }
				if ($st.result.value -eq 'complete') { break }
			}
			Invoke-Js 'document.fonts.ready.then(() => true)' | Out-Null
			# Elementor lazy-loads background images: a section shows none until its
			# IntersectionObserver adds e-lazyloaded on scroll, which never happens in a
			# capture that does not scroll. Add the class, as a visitor's scroll would.
			Invoke-Js "(async () => { document.querySelectorAll('.e-con.e-parent').forEach(s => s.classList.add('e-lazyloaded')); await new Promise(r => setTimeout(r, 500)); return true; })()" | Out-Null
			if ($steps) {
				try { Invoke-Steps $steps } catch { Write-Output "FAILED $name $($v.label): $($_.Exception.Message)"; continue }
			}
			Start-Sleep -Milliseconds 800
			if ($sel -eq 'viewport' -and $opt.crop) {
				$c = @($opt.crop -split ',' | ForEach-Object { [double]$_ })
				$shot = Send-Cdp 'Page.captureScreenshot' @{ format = 'png'; clip = @{ x = $c[0]; y = $c[1]; width = $c[2]; height = $c[3]; scale = 1 } }
				$rect = @{ w = $c[2]; h = $c[3]; sw = $c[2] }   # a crop is narrower than the page by design
			}
			elseif ($sel -eq 'viewport') {
				$shot = Send-Cdp 'Page.captureScreenshot' @{ format = 'png' }
				$rect = @{ w = $v.w; h = $v.h; sw = $v.w }
			}
			else {
				# fit=1 crops to the element's width as well (S06); otherwise the capture is the page's full width.
				$fit = if ($opt.fit) { 'true' } else { 'false' }
				$expr = "(() => { const e = document.querySelector('$sel'); if (!e) return null; const b = e.getBoundingClientRect(); const cw = document.documentElement.clientWidth; const x = $fit ? Math.max(0, b.left + scrollX - $pad) : 0; return { x, y: Math.max(0, b.top + scrollY - $pad), w: $fit ? Math.min(cw - x, b.width + 2 * $pad) : cw, h: b.height + 2 * $pad, sw: $fit ? 0 : document.documentElement.scrollWidth }; })()"
				$rect = (Send-Cdp 'Runtime.evaluate' @{ expression = $expr; returnByValue = $true }).result.value
				if (-not $rect) { Write-Output "MISSING $name $($v.label) ($sel)"; continue }
				$shot = Send-Cdp 'Page.captureScreenshot' @{ format = 'png'; captureBeyondViewport = $true; clip = @{ x = $rect.x; y = $rect.y; width = $rect.w; height = $rect.h; scale = 1 } }
			}
			$file = Join-Path $OutDir "$name-$($v.label).png"
			[IO.File]::WriteAllBytes($file, [Convert]::FromBase64String($shot.data))
			$overflow = if ($rect.sw -gt $rect.w) { " OVERFLOW scrollWidth=$($rect.sw)" } else { '' }
			Write-Output ("ok {0}-{1} {2}x{3} at {4}x{5}" -f $name, $v.label, [int]$rect.w, [int]$rect.h, $Scale, $overflow)
		}
	}
	$ws.Dispose()
}
finally {
	Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue
	Get-CimInstance Win32_Process -Filter "Name='chrome.exe' OR Name='msedge.exe'" | Where-Object { $_.CommandLine -like "*fortify-capture-profile*" } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
	foreach ($login in $sessions.Keys) {
		try { Invoke-Wp @('eval-file', 'scripts/capture/session.php', 'destroy', $login, $sessions[$login]) | Out-Null } catch { Write-Output "could not end the session for ${login}: it expires on its own in 30 minutes" }
	}
}
