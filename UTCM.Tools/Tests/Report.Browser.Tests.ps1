Import-Module "$PSScriptRoot\..\UTCM.Tools.psd1" -Force

BeforeAll {
    $script:browser = $null
    foreach ($candidate in @(
        (Get-Command msedge, chrome, chromium, chromium-browser -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source),
        "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe",
        "$env:ProgramFiles\Google\Chrome\Application\chrome.exe"
    )) {
        foreach ($path in @($candidate)) {
            if ($path -and (Test-Path -LiteralPath $path -PathType Leaf)) { $script:browser = $path; break }
        }
        if ($script:browser) { break }
    }
}

Describe 'HTML report browser interactions' {
    It 'supports workload filtering, property search, downloads, and accessible themes' {
        if (-not $script:browser) { Set-ItResult -Skipped -Because 'No Chromium-based browser was found.'; return }
        $html = InModuleScope UTCM.Tools {
            $items = @(
                [pscustomobject]@{ id = '1'; displayName = 'First'; workload = 'Entra'; type = 'microsoft.entra.policy'; data = @{ Nested = @{ Value = 'needle-token' } } }
                [pscustomobject]@{ id = '2'; displayName = 'Second'; workload = 'entra'; type = 'MICROSOFT.ENTRA.POLICY'; data = @{ Nested = @{ Value = 'other' } } }
                [pscustomobject]@{ id = '3'; displayName = 'Third'; workload = 'exchange'; type = 'microsoft.exchange.rule'; data = @{ State = 'enabled' } }
            )
            Format-UTCMSnapshotReportHtml -Items $items -SnapshotName 'Test' -SnapshotId 'test' -Created $null -Status 'succeeded' -GeneratedUtc 'now'
        }
        $testScript = @'
(async function () {
  const result = document.createElement('div');
  result.id = 'interaction-result';
  document.body.appendChild(result);
  function check(condition, message) { if (!condition) { throw new Error(message); } }
  try {
    const scope = document.querySelector('[data-scope=snapshot]');
    const tab = value => Array.from(scope.querySelectorAll('[data-workload-tab]')).find(t => t.dataset.workloadTab.toLowerCase() === value);
    const type = scope.querySelector('[data-f=type]');
    const count = () => scope.querySelector('[data-count]').textContent;
    check(count() === '3 items', 'initial count');
    tab('exchange').click();
    check(count() === '1 of 3 items match', 'exchange tab count');
    check(tab('exchange').getAttribute('aria-selected') === 'true', 'selected tab');
    tab('exchange').dispatchEvent(new KeyboardEvent('keydown', { key: 'Home', bubbles: true }));
    check(tab('').getAttribute('aria-selected') === 'true', 'keyboard tab navigation');
    tab('exchange').click();
    check(Array.from(type.options).find(o => o.value.toLowerCase() === 'microsoft.entra.policy').disabled, 'type options scoped');
    type.value = 'microsoft.exchange.rule';
    type.dispatchEvent(new Event('change', { bubbles: true }));
    tab('entra').click();
    check(type.value === '', 'incompatible type cleared');
    check(count() === '2 of 3 items match', 'case-insensitive workload grouping');
    check(location.hash.includes('wl='), 'tab state in link');
    const search = scope.querySelector('[data-f=q]');
    search.value = 'needle-token';
    search.dispatchEvent(new Event('input', { bubbles: true }));
    await new Promise(resolve => setTimeout(resolve, 200));
    check(count() === '1 of 3 items match', 'property search');
    const first = scope.querySelector('[data-id="1"]');
    check(first.querySelector('.props').textContent.includes('Nested.Value'), 'property table');
    check(first.querySelector('.raw').textContent.includes('needle-token'), 'raw JSON');
    let download;
    URL.createObjectURL = blob => { download = blob; return 'blob:synthetic'; };
    document.addEventListener('click', event => { if (event.target.matches('a[download]')) { event.preventDefault(); } }, true);
    scope.querySelector('[data-dl="json-filtered"]').click();
    const saved = JSON.parse(await download.text());
    check(saved.length === 1 && saved[0].id === '1' && saved[0].data.Nested.Value === 'needle-token', 'filtered JSON');

    const root = document.documentElement;
    const theme = document.querySelector('#report-theme');
    const base = document.querySelector('#report-theme-base');
    const accent = document.querySelector('#report-theme-accent');
    function select(control, value) {
      control.value = value;
      control.dispatchEvent(new Event('change', { bubbles: true }));
    }
    function luminance(hex) {
      const channels = hex.match(/[a-f0-9]{2}/gi).map(pair => parseInt(pair, 16) / 255);
      return channels.map(c => c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4)
        .reduce((sum, c, i) => sum + c * [0.2126, 0.7152, 0.0722][i], 0);
    }
    function contrast(a, b) {
      const values = [luminance(a), luminance(b)].sort((a, b) => b - a);
      return (values[0] + 0.05) / (values[1] + 0.05);
    }
    function checkPalette(label) {
      const css = getComputedStyle(root);
      const color = key => css.getPropertyValue('--cp-' + key).trim();
      for (const surface of ['bg', 'surface', 'surface-soft']) {
        check(contrast(color('text'), color(surface)) >= 4.5, label + ': text contrast on ' + surface);
        check(contrast(color('report-muted'), color(surface)) >= 4.5, label + ': muted text contrast on ' + surface);
        check(contrast(color('report-accent'), color(surface)) >= 3, label + ': accent contrast on ' + surface);
      }
    }
    check(theme.value === 'system' && base.parentElement.hidden, 'system default');
    check(root.dataset.theme === (matchMedia('(prefers-color-scheme: dark)').matches ? 'dark' : 'light'), 'system theme resolves');
    for (const palette of ['light', 'dark']) {
      select(theme, palette);
      check(root.dataset.theme === palette && root.dataset.accent === 'blue' && base.parentElement.hidden, palette + ' theme uses blue');
      checkPalette(palette);
    }
    select(theme, 'custom');
    check(!base.parentElement.hidden && !accent.parentElement.hidden, 'custom controls shown');
    for (const palette of ['light', 'dark']) {
      select(base, palette);
      for (const tone of ['blue', 'mono']) {
        select(accent, tone);
        check(root.dataset.theme === palette && root.dataset.accent === tone, 'custom palette applies');
        checkPalette(palette + ' ' + tone);
      }
    }
    check(location.hash.includes('theme=custom&themeBase=dark&themeAccent=mono'), 'custom palette saved in file URL');
    check(location.hash.includes('q=needle-token') && count() === '1 of 3 items match', 'theme selection preserves filters');
    select(theme, 'system');
    check(base.parentElement.hidden && !location.hash.includes('themeAccent='), 'system clears custom URL values');
    location.hash = '?theme=custom&themeBase=dark&themeAccent=rose';
    await new Promise(resolve => window.addEventListener('hashchange', resolve, { once: true }));
    check(root.dataset.theme === 'dark' && root.dataset.accent === 'blue', 'legacy rose links fall back to blue');
    result.textContent = 'PASS';
  } catch (error) {
    result.textContent = 'FAIL: ' + error.message;
  }
})();
'@
        $scriptText = ("`n$testScript`n").Replace("`r`n", "`n").Replace("`r", "`n")
        $sha = [System.Security.Cryptography.SHA256]::Create()
        try { $hash = 'sha256-' + [Convert]::ToBase64String($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($scriptText))) }
        finally { $sha.Dispose() }
        $html = $html.Replace("script-src '", "script-src '$hash' '").Replace('</body>', "<script>$scriptText</script></body>")
        $path = Join-Path $TestDrive 'browser-report.html'
        [IO.File]::WriteAllText($path, $html, [Text.UTF8Encoding]::new($false))
        $profile = Join-Path $TestDrive 'browser-profile'
        $url = ([uri]$path).AbsoluteUri
        $output = & $script:browser --headless=new --disable-gpu --disable-background-networking --no-first-run "--user-data-dir=$profile" --virtual-time-budget=3000 --dump-dom $url 2>$null | Out-String
        $LASTEXITCODE | Should -Be 0
        $result = [regex]::Match($output, '<div id="interaction-result">([^<]*)</div>').Groups[1].Value
        $result | Should -Be 'PASS'
    }
}
