# Record a clip (MP4, 30 fps, no audio) of a scripted browser session through Chrome's DevTools protocol.
#
#   powershell -ExecutionPolicy Bypass -File scripts\capture\record.ps1 -Script scripts\capture\clips\C04.txt -Out <folder>\C04-publish-everywhere.mp4
#
# Writes <name>.mp4 (high quality) and <name>-web.mp4 (smaller, fast start, for looping on a page).
# Frames come from Chrome's screencast at 1440 x 900; only time between "rec on" and "rec off"
# is kept, so page loads can be cut. Headless Chrome has no cursor, so a drawn one moves
# smoothly to each target and pulses on click. A script with no "rec on" makes no video
# (used for unrecorded setup or restore runs). See README.md in this folder.
#
# Clip script: one step per line; blank lines and # comments skipped.
#   user <login>            sign in as an existing user (session.php; ended after the run)
#   goto <url>              navigate and wait for the page to load
#   rec on | rec off        start or pause recording
#   move <selector> [ms]    move the cursor to the element (default 700 ms)
#   click <selector>        move there and click        clicknav <selector>  same, then wait for the new page
#   dblclick <selector>     move there and double-click
#   select <selector>       select the element's text (no cursor movement)
#   type <text>             type character by character
#                           (in double quotes to keep leading or trailing spaces)
#   key Enter|Tab|Escape    press a key
#   scrollto <selector>     smooth-scroll the element to the middle of the view
#   waitfor <selector>      wait until the element exists (up to 60 s)
#   wait <ms>               wait (recording continues)
#   js <expression>         run a script in the page (a promise is awaited)
# Selectors: CSS; "preview|<css>" looks inside Elementor's editor preview, "tinymce|<css>" inside the
# panel's text editor; "text=<label>"
# (or "preview|text=<label>") finds the visible element whose text is exactly <label>.
param(
	[Parameter(Mandatory = $true)][string]$Script,
	[string]$Out,
	[int]$Port = 9334,
	[string]$Chrome = 'C:\Program Files\Google\Chrome\Application\chrome.exe',
	[string]$Bash = 'C:\Program Files\Git\bin\bash.exe',
	[string]$Ffmpeg = ''
)
$ErrorActionPreference = 'Stop'
if (-not (Test-Path $Chrome)) { throw "Chrome not found at $Chrome; pass -Chrome." }
$W = 1440; $H = 900
$repo = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$profileDir = Join-Path $env:TEMP 'fortify-record-profile'
$frameDir = Join-Path $env:TEMP ('fortify-record-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Force $frameDir | Out-Null

function Find-Ffmpeg {
	if ($Ffmpeg) { return $Ffmpeg }
	$c = Get-Command ffmpeg -ErrorAction SilentlyContinue
	if ($c) { return $c.Source }
	$f = Get-ChildItem "$env:LOCALAPPDATA\Microsoft\WinGet\Packages" -Recurse -Filter ffmpeg.exe -ErrorAction SilentlyContinue | Select-Object -First 1
	if ($f) { return $f.FullName }
	throw 'ffmpeg not found; install it (winget install Gyan.FFmpeg) or pass -Ffmpeg <path>.'
}

function Invoke-Wp([string[]]$wpArgs) {
	if (-not (Test-Path $Bash)) { throw "Git Bash not found at $Bash; pass -Bash." }
	Push-Location $repo
	try {
		$o = & $Bash 'scripts/wp' @wpArgs
		if ($LASTEXITCODE -ne 0) { throw "scripts/wp $($wpArgs -join ' ') failed" }
		return ($o -join "`n")
	}
	finally { Pop-Location }
}

$sessions = @{}
$proc = Start-Process -FilePath $Chrome -PassThru -ArgumentList @(
	'--headless=new', '--disable-gpu', '--hide-scrollbars', "--remote-debugging-port=$Port",
	"--user-data-dir=$profileDir", '--no-first-run', '--no-default-browser-check', "--window-size=$W,$H", 'about:blank'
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

	# --- DevTools connection with an event pump (screencast frames arrive as events) ---
	$script:id = 0
	$script:recv = $null
	$script:rbuf = New-Object byte[] 1048576
	$script:rms = New-Object IO.MemoryStream
	$script:recording = $false
	$script:frames = New-Object System.Collections.ArrayList   # @{ file; t } (t = virtual seconds)
	$script:virt = 0.0          # recorded seconds before the current "rec on"
	$script:recStart = 0.0      # wall-clock seconds at the current "rec on"
	$script:loaded = $false
	$script:n = 0

	function Get-Now { [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds() / 1000.0 }

	function Send-Raw([string]$method, $params) {
		$script:id++
		$json = @{ id = $script:id; method = $method; params = $params } | ConvertTo-Json -Depth 10 -Compress
		$b = [Text.Encoding]::UTF8.GetBytes($json)
		$ws.SendAsync([ArraySegment[byte]]$b, 'Text', $true, [Threading.CancellationToken]::None).Wait()
		return $script:id
	}

	# One whole message, or $null if none arrives within $ms.
	function Read-Message([int]$ms) {
		$deadline = (Get-Now) + $ms / 1000.0
		while ($true) {
			if (-not $script:recv) { $script:recv = $ws.ReceiveAsync([ArraySegment[byte]]$script:rbuf, [Threading.CancellationToken]::None) }
			$left = [int][Math]::Max(0, ($deadline - (Get-Now)) * 1000)
			if (-not $script:recv.Wait($left)) { return $null }
			$r = $script:recv.Result; $script:recv = $null
			$script:rms.Write($script:rbuf, 0, $r.Count)
			if ($r.EndOfMessage) {
				$text = [Text.Encoding]::UTF8.GetString($script:rms.ToArray())
				$script:rms.SetLength(0)
				return ($text | ConvertFrom-Json)
			}
		}
	}

	function Save-Frame([string]$b64, [double]$wall) {
		$script:n++
		$file = Join-Path $frameDir ('f{0:D6}.jpg' -f $script:n)
		[IO.File]::WriteAllBytes($file, [Convert]::FromBase64String($b64))
		[void]$script:frames.Add(@{ file = $file; t = $script:virt + [Math]::Max(0, $wall - $script:recStart) })
	}

	function Use-Event($m) {
		if ($m.method -eq 'Page.screencastFrame') {
			Send-Raw 'Page.screencastFrameAck' @{ sessionId = $m.params.sessionId } | Out-Null
			if ($script:recording) { Save-Frame $m.params.data (Get-Now) }
		}
		elseif ($m.method -eq 'Page.loadEventFired') { $script:loaded = $true }
		elseif ($m.method -eq 'Page.javascriptDialogOpening') {
			# A dialog (such as Elementor's "leave page?") would block the page; accept it and say so.
			Write-Output "  (accepted a '$($m.params.type)' dialog: $($m.params.message))"
			Send-Raw 'Page.handleJavaScriptDialog' @{ accept = $true } | Out-Null
		}
	}

	function Send-Cdp([string]$method, $params = @{}, [int]$timeoutMs = 60000) {
		$myId = Send-Raw $method $params
		$deadline = (Get-Now) + $timeoutMs / 1000.0
		while ($true) {
			$left = [int](($deadline - (Get-Now)) * 1000)
			$m = if ($left -gt 0) { Read-Message $left } else { $null }
			if (-not $m) { throw "$method timed out" }
			if ($m.id -eq $myId) {
				if ($m.error) { throw "$method failed: $($m.error.message)" }
				return $m.result
			}
			if ($m.method) { Use-Event $m }
		}
	}

	function Wait-Ms([int]$ms) {
		$deadline = (Get-Now) + $ms / 1000.0
		while ($true) {
			$left = [int](($deadline - (Get-Now)) * 1000)
			if ($left -le 0) { return }
			$m = Read-Message $left
			if ($m -and $m.method) { Use-Event $m }
		}
	}

	function Invoke-Js([string]$expr) {
		$r = Send-Cdp 'Runtime.evaluate' @{ expression = $expr; awaitPromise = $true; returnByValue = $true }
		if ($r.exceptionDetails) { throw "script error: $($r.exceptionDetails.exception.description)" }
		return $r.result.value
	}

	# JS returning the element's top-page position for a selector (see header), or null.
	function Get-PosJs([string]$sel, [string]$what = 'pos') {
		# The frame an element lives in: Elementor's preview, the panel's active text editor, or the page.
		$frame = $null; $s = $sel
		if ($sel.StartsWith('preview|')) { $frame = "document.getElementById('elementor-preview-iframe')"; $s = $sel.Substring(8) }
		elseif ($sel.StartsWith('tinymce|')) { $frame = "(window.tinymce && tinymce.activeEditor && tinymce.activeEditor.iframeElement)"; $s = $sel.Substring(8) }
		$byText = $s.StartsWith('text=')
		$q = $(if ($byText) { $s.Substring(5) } else { $s }) | ConvertTo-Json -Compress
		$doc = if ($frame) { "(() => { const f = $frame; return f && f.contentDocument; })()" } else { 'document' }
		$find = if ($byText) { "[...d.querySelectorAll('a,button,span,div,li,label')].filter(e => e.offsetParent !== null && e.innerText && e.innerText.trim() === q).pop()" } else { 'd.querySelector(q)' }
		$off = if ($frame) { "$frame.getBoundingClientRect()" } else { '{left: 0, top: 0}' }
		$act = switch ($what) {
			'scroll' { "e.scrollIntoView({block: 'center', behavior: 'smooth'}); return true;" }
			'select' { "const w = e.ownerDocument.defaultView, r = e.ownerDocument.createRange(); r.selectNodeContents(e); const s = w.getSelection(); s.removeAllRanges(); s.addRange(r); return true;" }
			default { "const o = $off, b = e.getBoundingClientRect(); return { x: o.left + b.left + b.width / 2, y: o.top + b.top + b.height / 2 };" }
		}
		return "(() => { const d = $doc; if (!d) return null; const q = $q; const e = $find; if (!e) return null; $act })()"
	}

	function Wait-For([string]$sel, [int]$seconds = 60) {
		$js = Get-PosJs $sel
		for ($i = 0; $i -lt $seconds * 4; $i++) {
			$p = Invoke-Js $js
			if ($p) { return $p }
			Wait-Ms 250
		}
		throw "timed out waiting for $sel"
	}

	# --- the drawn cursor ---
	$cursorJs = @'
(() => {
  if (window.top !== window) return;
  const make = () => {
    if (document.getElementById('__fxcursor')) return;
    const c = document.createElement('div');
    c.id = '__fxcursor';
    c.innerHTML = '<svg width="26" height="26" viewBox="0 0 24 24"><path d="M5 3l14 8.5-6.2 1.3 3.6 7.1-2.6 1.3-3.6-7.1L5 18.5z" fill="#111" stroke="#fff" stroke-width="1.6" stroke-linejoin="round"/></svg><span></span>';
    c.style.cssText = 'position:fixed;left:0;top:0;width:26px;height:26px;z-index:2147483647;pointer-events:none;transform:translate(-5px,-3px);';
    const ring = c.querySelector('span');
    ring.style.cssText = 'position:absolute;left:-13px;top:-13px;width:36px;height:36px;border-radius:50%;border:3px solid rgba(80,70,229,.7);opacity:0;transform:scale(.4);transition:opacity .25s,transform .25s;';
    document.documentElement.appendChild(c);
    window.__fxCursor = {
      to(x, y) { c.style.left = x + 'px'; c.style.top = y + 'px'; },
      glide(x0, y0, x1, y1, ms) {
        return new Promise(done => {
          const t0 = performance.now();
          const ease = t => t < .5 ? 4 * t * t * t : 1 - Math.pow(-2 * t + 2, 3) / 2;
          const step = now => {
            const t = Math.min(1, (now - t0) / ms), e = ease(t);
            this.to(x0 + (x1 - x0) * e, y0 + (y1 - y0) * e);
            if (t < 1) requestAnimationFrame(step); else done(true);
          };
          requestAnimationFrame(step);
        });
      },
      pulse() { ring.style.opacity = '1'; ring.style.transform = 'scale(1)'; setTimeout(() => { ring.style.opacity = '0'; ring.style.transform = 'scale(.4)'; }, 260); }
    };
  };
  if (document.documentElement) make(); else document.addEventListener('DOMContentLoaded', make);
  document.addEventListener('DOMContentLoaded', make);
})();
'@
	$script:cx = [double]($W / 2); $script:cy = [double]($H / 2)
	function Set-Cursor { Invoke-Js "(() => { if (!window.__fxCursor) return false; window.__fxCursor.to($($script:cx), $($script:cy)); return true; })()" | Out-Null }

	# The drawn cursor glides inside the page (one call, animated by the page itself, so it stays
	# smooth while frames are being saved); one real mouse move at the end gives hover effects.
	function Move-Cursor([double]$x, [double]$y, [int]$ms = 700) {
		$inv = [Globalization.CultureInfo]::InvariantCulture
		$a = @($script:cx, $script:cy, $x, $y) | ForEach-Object { $_.ToString('0.##', $inv) }
		Invoke-Js "window.__fxCursor ? window.__fxCursor.glide($($a[0]), $($a[1]), $($a[2]), $($a[3]), $ms) : true" | Out-Null
		$script:cx = $x; $script:cy = $y
		Send-Cdp 'Input.dispatchMouseEvent' @{ type = 'mouseMoved'; x = $x; y = $y } | Out-Null
	}

	function Send-Click([int]$count = 1) {
		Invoke-Js 'window.__fxCursor && window.__fxCursor.pulse()' | Out-Null
		for ($c = 1; $c -le $count; $c++) {
			Send-Cdp 'Input.dispatchMouseEvent' @{ type = 'mousePressed'; x = $script:cx; y = $script:cy; button = 'left'; clickCount = $c } | Out-Null
			Wait-Ms 60
			Send-Cdp 'Input.dispatchMouseEvent' @{ type = 'mouseReleased'; x = $script:cx; y = $script:cy; button = 'left'; clickCount = $c } | Out-Null
			if ($c -lt $count) { Wait-Ms 80 }
		}
	}

	function Wait-Load([int]$seconds = 90) {
		for ($i = 0; $i -lt $seconds * 10 -and -not $script:loaded; $i++) { Wait-Ms 100 }
		if (-not $script:loaded) { throw 'page did not finish loading' }
		Invoke-Js 'document.fonts.ready.then(() => true)' | Out-Null
		Invoke-Js "(async () => { document.querySelectorAll('.e-con.e-parent').forEach(s => s.classList.add('e-lazyloaded')); await new Promise(r => setTimeout(r, 400)); return true; })()" | Out-Null
		Set-Cursor
	}

	function Send-Key([string]$key) {
		$codes = @{ Enter = 13; Tab = 9; Escape = 27 }
		if (-not $codes.ContainsKey($key)) { throw "unknown key $key" }
		$text = if ($key -eq 'Enter') { "`r" } else { '' }
		Send-Cdp 'Input.dispatchKeyEvent' @{ type = 'keyDown'; key = $key; code = $key; windowsVirtualKeyCode = $codes[$key]; text = $text } | Out-Null
		Send-Cdp 'Input.dispatchKeyEvent' @{ type = 'keyUp'; key = $key; code = $key; windowsVirtualKeyCode = $codes[$key] } | Out-Null
	}

	function Set-Recording([bool]$on) {
		$now = Get-Now
		if ($on -and -not $script:recording) {
			$script:recStart = $now
			$script:recording = $true
			# The screencast only sends a frame when something changes: start from the current screen.
			$shot = Send-Cdp 'Page.captureScreenshot' @{ format = 'jpeg'; quality = 92 }
			Save-Frame $shot.data $now
		}
		elseif (-not $on -and $script:recording) {
			$script:recording = $false
			$script:virt += $now - $script:recStart
			[void]$script:frames.Add(@{ file = $null; t = $script:virt })   # end of a segment
		}
	}

	Send-Cdp 'Page.enable' | Out-Null
	Send-Cdp 'Emulation.setDeviceMetricsOverride' @{ width = $W; height = $H; deviceScaleFactor = 1; mobile = $false } | Out-Null
	Send-Cdp 'Page.addScriptToEvaluateOnNewDocument' @{ source = $cursorJs } | Out-Null
	Send-Cdp 'Page.startScreencast' @{ format = 'jpeg'; quality = 92; maxWidth = $W; maxHeight = $H; everyNthFrame = 1 } | Out-Null

	foreach ($raw in Get-Content $Script) {
		$l = $raw.Trim()
		if (-not $l -or $l.StartsWith('#')) { continue }
		$verb, $rest = $l -split '\s+', 2
		Write-Output "  $l"
		switch ($verb) {
			'user' {
				$s = (Invoke-Wp @('eval-file', 'scripts/capture/session.php', 'create', $rest, '30')) | ConvertFrom-Json
				$sessions[$rest] = $s.token
				foreach ($c in $s.cookies) { Send-Cdp 'Network.setCookie' @{ name = $c.name; value = $c.value; url = 'http://fortify-demo.local'; path = $c.path; httpOnly = $true } | Out-Null }
			}
			'goto' { $script:loaded = $false; Send-Cdp 'Page.navigate' @{ url = $rest } | Out-Null; Wait-Load }
			'rec' { Set-Recording ($rest -eq 'on') }
			'move' {
				$a = $rest -split '\s+(?=\d+$)'
				$p = Wait-For $a[0] 30
				Move-Cursor $p.x $p.y $(if ($a.Count -gt 1) { [int]$a[1] } else { 700 })
			}
			'click' { $p = Wait-For $rest 30; Move-Cursor $p.x $p.y; Wait-Ms 150; Send-Click 1 }
			'dblclick' { $p = Wait-For $rest 30; Move-Cursor $p.x $p.y; Wait-Ms 150; Send-Click 2 }
			'clicknav' { $p = Wait-For $rest 30; Move-Cursor $p.x $p.y; Wait-Ms 150; $script:loaded = $false; Send-Click 1; Wait-Load }
			'select' { Wait-For $rest 30 | Out-Null; Invoke-Js (Get-PosJs $rest 'select') | Out-Null }
			'type' { $text = if ($rest -match '^"(.*)"$') { $Matches[1] } else { $rest }; foreach ($ch in $text.ToCharArray()) { Send-Cdp 'Input.insertText' @{ text = [string]$ch } | Out-Null; Wait-Ms 140 } }
			'key' { Send-Key $rest }
			'scrollto' { Wait-For $rest 30 | Out-Null; Invoke-Js (Get-PosJs $rest 'scroll') | Out-Null; Wait-Ms 900 }
			'waitfor' { Wait-For $rest | Out-Null }
			'wait' { Wait-Ms ([int]$rest) }
			'js' { Invoke-Js $rest | Out-Null }
			default { throw "unknown step '$verb'" }
		}
	}
	Set-Recording $false
	Send-Cdp 'Page.stopScreencast' | Out-Null
	$ws.Dispose()

	$shots = @($script:frames | Where-Object { $_.file })
	if (-not $shots.Count) { Write-Output 'no recording (no "rec on" step)'; return }
	if (-not $Out) { throw 'pass -Out <file.mp4> for a script that records' }

	# Concat list: each frame lasts until the next frame or the end of its segment.
	$list = New-Object System.Text.StringBuilder
	for ($i = 0; $i -lt $script:frames.Count; $i++) {
		$f = $script:frames[$i]
		if (-not $f.file) { continue }
		$next = $script:frames[$i + 1]
		$d = [Math]::Max(0.001, $next.t - $f.t)
		[void]$list.AppendLine("file '$($f.file -replace '\\', '/')'")
		[void]$list.AppendLine(('duration {0:0.000}' -f $d).Replace(',', '.'))
	}
	[void]$list.AppendLine("file '$($shots[-1].file -replace '\\', '/')'")
	$listFile = Join-Path $frameDir 'frames.txt'
	[IO.File]::WriteAllText($listFile, $list.ToString())

	$ff = Find-Ffmpeg
	New-Item -ItemType Directory -Force (Split-Path -Parent ([IO.Path]::GetFullPath($Out))) | Out-Null
	$web = [IO.Path]::ChangeExtension($Out, $null).TrimEnd('.') + '-web.mp4'
	# -t: the concat demuxer holds the last frame on past the end; cut at the recorded length.
	$len = $script:virt.ToString('0.000', [Globalization.CultureInfo]::InvariantCulture)
	& $ff -hide_banner -loglevel error -y -f concat -safe 0 -i $listFile -vf "fps=30,scale=${W}:${H},format=yuv420p" -t $len -c:v libx264 -preset slow -crf 16 -an -movflags +faststart $Out
	if ($LASTEXITCODE -ne 0) { throw 'ffmpeg failed (high quality)' }
	& $ff -hide_banner -loglevel error -y -i $Out -c:v libx264 -preset slow -crf 27 -an -movflags +faststart $web
	if ($LASTEXITCODE -ne 0) { throw 'ffmpeg failed (web)' }
	Write-Output ('ok {0} ({1:0.0} s, {2} frames) and {3}' -f $Out, $script:virt, $shots.Count, $web)
}
finally {
	Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue
	Get-CimInstance Win32_Process -Filter "Name='chrome.exe' OR Name='msedge.exe'" | Where-Object { $_.CommandLine -like "*fortify-record-profile*" } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
	foreach ($login in $sessions.Keys) {
		try { Invoke-Wp @('eval-file', 'scripts/capture/session.php', 'destroy', $login, $sessions[$login]) | Out-Null } catch { Write-Output "could not end the session for ${login}: it expires on its own in 30 minutes" }
	}
	Remove-Item -Recurse -Force $frameDir -ErrorAction SilentlyContinue
}
