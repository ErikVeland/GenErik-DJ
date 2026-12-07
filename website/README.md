# GenErik DJ website

Canonical origin: https://dj.generik.au

The site uses static HTML and custom CSS. The hero controls and controller filters use local JavaScript. The pages work without browser storage or an external font service.

## Build and check

```sh
python3 website/build.py
python3 website/tests/check_site.py
python3 website/serve.py
```

Open http://127.0.0.1:4318 for local review. The build uses Python's standard library and does not access the network.
Edit pages in `content/`, styling in `assets/site.css` and product identity in `site.json`.
Keep development claims separate from release-approved features.

## Public App Store fields

| Field | URL |
| --- | --- |
| Marketing | https://dj.generik.au/ |
| Support | https://dj.generik.au/support |
| Privacy policy | https://dj.generik.au/privacy |
| Privacy choices | https://dj.generik.au/privacy/choices |
| Accessibility | https://dj.generik.au/accessibility |

Do not add an App Store badge until the actual public listing exists.
App Store Connect field changes are separate from website publication.
The app purchase page now points at the canonical privacy route. No app build was made for this website task.

## Assets

Feature images use direct captures of the running app with real music loaded or shown in the library. Keep the app content intact when resizing a capture. Use the visible caption to name the device or feature.
The hero video uses Erik’s iPad screen recording `RPReplay_Final1796511951.webm`. The website copy is a silent 1600 × 1200 WebM at 60 frames per second.
The two-deck still, video poster and link preview use the same frame from that recording.
`image-provenance.json` records the capture, source checksum and web asset for every image that shows the app.
`prepare_assets.py` extracts the recorded frame with FFmpeg and uses ImageMagick to make proportional copies. Normal site builds use the committed assets.
Archivo is self-hosted under the included SIL Open Font License. Its Latin subset preserves variable weight and width data.
Application notices retain the supplied licence text verbatim.

## Hosting

The Glasscode server serves `/var/www/generik/current` through a dedicated Nginx virtual host.
Versioned folders in `/var/www/generik/releases` preserve prior deployments.
`deploy/nginx.conf` contains the production virtual host. `deploy/http-bootstrap.conf` is only for initial certificate issuance.
DNS must point `dj.generik.au` at the Glasscode server. The certificate uses the existing Certbot webroot and scheduled renewal.
The legacy Glasscode hostname has no DNS record. Its HTTP host, if later configured, redirects to the canonical origin.
Do not publish a second copy under another host.

## Release checks

See `../docs/coordination/website-r291.md` for the feature audit, deployment evidence and remaining release checks.
The site documents the iPhone, iPad and Mac App Store releases. Update the version and store link for each platform in `site.json` when release details change. Keep dated, source-linked competitor counts in `controller-comparison.json`.

## Publish

1. Commit the change on its feature branch.
2. Merge the branch into `main`.
3. Run `bash website/deploy/publish.sh`.
4. Check the public routes and `build.json` source revision.

The script refuses uncommitted source and reuses the existing SSH host configuration.
It preserves the previous site folder and Nginx configuration.
To roll back, point `current` at a retained release folder and reload Nginx after its configuration check passes.
