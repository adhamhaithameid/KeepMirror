# Releasing

## One-time setup

1. Add the Sparkle private key as the repository secret `SPARKLE_PRIVATE_KEY`.
   The key is in the login keychain of the Mac that created it, under the account `keepmirror`.

   ```sh
   TOOL="$(find .derived-data/SourcePackages/artifacts -name generate_keys -type f | head -1)"
   "$TOOL" --account keepmirror -x /tmp/sparkle.key
   gh secret set SPARKLE_PRIVATE_KEY < /tmp/sparkle.key
   rm /tmp/sparkle.key
   ```

   Keep a backup of this key. Without it, installed copies cannot accept updates.

2. For the website, add `CLOUDFLARE_API_TOKEN` (permission: Cloudflare Pages, Edit) and `CLOUDFLARE_ACCOUNT_ID`.
3. Create the Pages project once: `npx wrangler pages project create keepmirror --production-branch=main`.

## Each release

1. In `project.yml`, set `MARKETING_VERSION` and increase `CURRENT_PROJECT_VERSION`.
2. Run `xcodegen generate` and `./script/run_release_checks.sh`.
3. Commit and push to `main`.
4. Tag and push: `git tag v1.1.0 && git push origin v1.1.0`.

The `Release` workflow builds the installers, signs `appcast.xml`, publishes the GitHub release and updates `Casks/keepmirror.rb`.

## Custom domain

1. Deploy the website and confirm that `https://keepmirror.pages.dev` loads.
2. In the Cloudflare Pages project, add the custom domain `keepmirror.adhamhaithameid.is-a.dev`.
3. Fork [is-a-dev/register](https://github.com/is-a-dev/register), copy `packaging/is-a.dev/keepmirror.adhamhaithameid.json` to `domains/`, and open a pull request with their template.

## Notarization (optional)

With an Apple Developer ID, `script/notarize_release.sh` produces notarized artifacts and removes the Gatekeeper warning.
