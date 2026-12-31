<script>
  import { onMount } from "svelte";

  const brew = "brew tap adhamhaithameid/keepmirror https://github.com/adhamhaithameid/KeepMirror && brew install --cask keepmirror";
  const releasesPage = "https://github.com/adhamhaithameid/KeepMirror/releases/latest";
  const idle = "A browser preview of the mirror.";

  let video;
  let stream = $state(null);
  let status = $state(idle);
  let clock = $state("9:41");
  let flash = $state(false);
  let copied = $state(false);
  let assets = $state({});
  let total = $state(0);

  // Browser demo of the mirror. The stream never leaves the page.
  function stop() {
    stream?.getTracks().forEach((track) => track.stop());
    stream = null;
    if (video) video.srcObject = null;
    status = idle;
  }

  async function toggle() {
    if (stream) return stop();
    let media;
    try {
      media = await navigator.mediaDevices.getUserMedia({ video: true });
    } catch {
      status = "The camera is blocked. Allow it in your browser to try the mirror.";
      return;
    }
    video.srcObject = media;
    await video.play();
    stream = media;
    status = "Live. Nothing is recorded or sent.";
  }

  function shoot() {
    flash = true;
    requestAnimationFrame(() => requestAnimationFrame(() => (flash = false)));
    status = "Click. The app saves a real photo; this demo does not.";
  }

  async function copy() {
    await navigator.clipboard.writeText(brew);
    copied = true;
    setTimeout(() => (copied = false), 2000);
  }

  // Direct asset links and the real download count. Without the API, links go to the release page.
  async function loadReleases() {
    const response = await fetch("https://api.github.com/repos/adhamhaithameid/KeepMirror/releases");
    const releases = response.ok ? await response.json() : [];
    if (!releases.length) return;
    for (const suffix of ["universal.dmg", "universal.pkg", "arm64.zip", "x86_64.zip"]) {
      const asset = releases[0].assets.find((a) => a.name.endsWith(suffix));
      if (asset) assets[suffix] = asset.browser_download_url;
    }
    total = releases
      .flatMap((release) => release.assets)
      .filter((asset) => /\.(dmg|zip|pkg)$/.test(asset.name))
      .reduce((sum, asset) => sum + asset.download_count, 0);
  }

  onMount(() => {
    const tick = () => (clock = new Date().toLocaleTimeString([], { hour: "numeric", minute: "2-digit" }));
    tick();
    const timer = setInterval(tick, 30_000);
    loadReleases().catch(() => {});
    return () => {
      clearInterval(timer);
      stop();
    };
  });
</script>

<svelte:document onvisibilitychange={() => document.hidden && stream && stop()} />

<svelte:head>
  <title>KeepMirror: a mirror in your Mac menu bar</title>
  <meta name="description" content="Open a camera mirror from the Mac menu bar, check your framing, take a photo and get back to work. Runs on Apple silicon and Intel.">
  <meta property="og:title" content="KeepMirror: a mirror in your Mac menu bar">
  <meta property="og:description" content="Check yourself before the call. Free for noncommercial use, runs locally.">
  <meta property="og:type" content="website">
  <meta property="og:image" content="https://keepmirror.pages.dev/icon.png">
  <meta name="theme-color" content="#f5f6f8" media="(prefers-color-scheme: light)">
  <meta name="theme-color" content="#14171c" media="(prefers-color-scheme: dark)">
  <link rel="icon" type="image/png" href="/icon.png">
</svelte:head>

<nav>
  <div class="wrap row">
    <a class="brand" href="#top"><img src="/icon.png" alt="" width="30" height="30">KeepMirror</a>
    <div class="links">
      <a href="#features">Features</a>
      <a href="#download">Download</a>
      <a href="#privacy">Privacy</a>
      <a href="/links/" data-sveltekit-reload>All links</a>
      <a href="https://github.com/adhamhaithameid/KeepMirror">GitHub</a>
    </div>
  </div>
</nav>

<main id="top">
  <header class="wrap hero">
    <div>
      <h1>Check yourself before the call</h1>
      <p class="lead">KeepMirror puts a camera mirror in your Mac menu bar. One click opens it, one click closes it, and the camera turns off at once.</p>
      <div class="actions">
        <a class="button primary" href="#download">Download for Mac</a>
        <button class="button" type="button" onclick={toggle}>{stream ? "Turn the camera off" : "Try the mirror here"}</button>
      </div>
      <p class="meta">macOS 13 Ventura or newer. Apple silicon and Intel.{#if total >= 50}{` ${total.toLocaleString()} downloads so far.`}{/if}</p>
    </div>

    <figure class="mac">
      <div class="menubar" aria-hidden="true"><span class="mirror-icon"></span><span>{clock}</span></div>
      <div class="popover" class:live={stream}>
        <video bind:this={video} playsinline muted></video>
        <div class="flash" class:on={flash} aria-hidden="true"></div>
        <p class="placeholder">Your camera stays in this tab. Nothing is recorded or sent.</p>
        {#if stream}
          <button class="shutter" type="button" onclick={shoot}>Take a photo</button>
        {/if}
      </div>
      <figcaption role="status">{status}</figcaption>
    </figure>
  </header>

  <section id="features" class="wrap">
    <h2>Small app, the useful parts</h2>
    <dl class="features">
      <div><dt>Opens from anywhere</dt><dd>Click the menu bar icon, press Command+Shift+M, or hover over the notch.</dd></div>
      <div><dt>Takes the photo</dt><dd>Click the preview or press Space. Countdown of 3 or 5 seconds. PNG, JPEG or HEIF.</dd></div>
      <div><dt>Shows your mic level</dt><dd>See that your microphone hears you before the meeting does.</dd></div>
      <div><dt>Works with Siri and Shortcuts</dt><dd>Open the mirror, take a photo or read your streak from a shortcut.</dd></div>
      <div><dt>Keeps score, if you like</dt><dd>Daily streaks and achievements, stored only on your Mac.</dd></div>
      <div><dt>Updates itself</dt><dd>Signed updates arrive in the app. Notifications are optional.</dd></div>
    </dl>
  </section>

  <section id="download" class="wrap">
    <h2>Download</h2>
    <p class="muted">Install with Homebrew:</p>
    <div class="command">
      <code>{brew}</code>
      <button class="button small" type="button" onclick={copy}>{copied ? "Copied" : "Copy"}</button>
    </div>
    <table>
      <thead><tr><th scope="col">Package</th><th scope="col">For</th><th scope="col"><span class="sr">Link</span></th></tr></thead>
      <tbody>
        <tr><th scope="row">Disk image</th><td>Every supported Mac. Drag to Applications.</td><td><a href={assets["universal.dmg"] ?? releasesPage}>Get .dmg</a></td></tr>
        <tr><th scope="row">Installer package</th><td>Every supported Mac. Guided or managed install.</td><td><a href={assets["universal.pkg"] ?? releasesPage}>Get .pkg</a></td></tr>
        <tr><th scope="row">Apple silicon only</th><td>M1 and newer. Smaller download.</td><td><a href={assets["arm64.zip"] ?? releasesPage}>Get .zip</a></td></tr>
        <tr><th scope="row">Intel only</th><td>Intel Macs on macOS 13 or newer. Smaller download.</td><td><a href={assets["x86_64.zip"] ?? releasesPage}>Get .zip</a></td></tr>
      </tbody>
    </table>
    <p class="muted">KeepMirror is not notarized by Apple yet. If macOS blocks the first launch, open System Settings, then Privacy &amp; Security, and click Open Anyway.</p>
  </section>

  <section id="privacy" class="wrap">
    <h2>Private by default</h2>
    <p>The app asks for the camera, and for the microphone only if you turn on the level meter. It has no account and no analytics. Photos, settings and stats stay on your Mac. The only network request is the update check, which you can turn off.</p>
  </section>
</main>

<footer class="wrap">
  <a href="https://github.com/adhamhaithameid/KeepMirror/releases">Releases</a>
  <a href="https://github.com/adhamhaithameid/KeepMirror/blob/main/docs/faq.md">FAQ</a>
  <a href="https://github.com/adhamhaithameid/KeepMirror/blob/main/docs/privacy.md">Privacy policy</a>
  <a href="https://github.com/adhamhaithameid/KeepMirror/blob/main/LICENSE.md">License</a>
  <a href="https://buymeacoffee.com/adhamhaithameid">Buy Me a Coffee</a>
  <p>Made by <a href="https://github.com/adhamhaithameid">Adham Haitham Eid</a></p>
</footer>
