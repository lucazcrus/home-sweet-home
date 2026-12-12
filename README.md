# Home Sweet Home · 3D Studio

A web viewer for exploring the home's architecture, lighting and decor in 3D. Built with React, TypeScript, Vite and Three.js/WebGL. The interface is in English.

- 3D, floor plan, front and pool views, plus an indoor walkthrough with ceilings.
- Day/Night lighting and room isolation.
- Office, open-air winter garden, guest bedroom and powder rooms with revised access.
- Kitchen island with an open seating side and three wood stools with moss-green upholstery.
- Black 2022 Tiggo 5x Turbo and blue Volvo EX30 modeled from references.
- Furniture editing by coordinates, browser storage, and JSON import/export.

## Camera navigation

The project opens in an overview with low walls and the roof hidden. Fit view
calculates the full model or isolated room bounds for the current viewport.

- Hold **Space + drag** to pan the view, or drag with the right mouse button. On macOS, **View → Pan Tool** makes the primary drag pan.
- Drag to orbit/tilt. Middle-drag also orbits. The floor plan stays overhead and uses drag to pan.
- Scroll to zoom toward the cursor. Pinch and two-finger pan are available on touchscreens.
- **WASD / arrow keys** move relative to the camera. Hold **Shift** to move faster.
- **Q / E** rotate the camera by 45 degrees. **F** fits the current view or room.
- Navigation gestures do not select or transform furniture. A stationary click selects a piece for editing in the inspector.
- Double-click a room to isolate and frame it. Press **Esc** to return to the whole house with the previous view and display settings.
- Right-click the scene, or press **Shift + F10** while the scene has focus, to show or hide walls, roof, ceilings, floors and site, or switch to low walls. On macOS, **Control-click** also opens the menu.

## Surface and lighting quality

The viewer uses shared procedural PBR surfaces for timber, staggered wood flooring,
plaster, natural stone, concrete, porcelain, pale veined stone, upholstery,
woven rugs, cane, turf and pool mosaics. Color, shallow relief and roughness are
separate; bump and roughness share one packed texture. Texture scale is expressed
in meters, including furniture and circular surfaces. Existing architectural UVs
remain continuous across adjoining slabs.

The surface library uses 512–1024px textures, approximately 80 MiB including mipmaps,
with no external asset requests. HDR sky reflections, small joinery bevels and
sewn upholstery edges, curved cushions, draped blankets and open woven panels add definition.
Cars have sculpted body panels, layered optics, modeled cabins, 3D tire treads,
drilled brakes and machined wheel geometry; each stays below 300k triangles. Static batching, cached occlusion, adaptive
resolution and render-on-demand remain enabled. The drawing buffer supports up to 8.3 million pixels, with up to 2× pixel density
and adaptive resolution while moving. Sun shadows use 4096px maps and cached
occlusion runs at 75% resolution. GPU frame rate should be
measured on the target presentation device with `?perf`.

## Local weather

The scene checks Open-Meteo for current conditions at the approximate center of
Indaiatuba every 10 minutes while visible. The footer shows the date, city and
weather icon. Hover over it for conditions, temperature, reading time, wind and gusts.
Cloud cover softens daylight and pool highlights. Rain falls on the lot and the
open courtyard, with roofs sheltering the interior. Trees use the reported wind
speed, direction and gusts. Reduced motion holds the canopy and raindrops still.

The **Auto** lighting preset follows local day and night. **Day**, **Night** and
**Dinner** let you set the lighting while the weather continues to update. Click
a fixture in the 3D scene to switch its light individually. Manual switches stay
in effect during the session, including when the ambient preset changes. The
dining pendant also has a dimmer. The
last reading stays available for up to two hours if the network drops. The
weather request uses city coordinates, and the app runs offline with its bundled
scene assets.

## macOS app

On a Mac with Node.js 24, the npm dependencies and Xcode Command Line Tools that include the macOS 26 SDK, run:

```bash
npm run build:mac
open "dist-mac/Home Sweet Home.app"
```

The build packages the viewer and its 3D assets in a Swift/AppKit app. It uses the Mac's WebKit and loads the bundled files without a server or network connection. The build targets the architecture of the Mac running the command and uses a local ad-hoc signature. Quit the app before rebuilding it.

**Save** stores the desktop project in `~/Library/Application Support/Home Sweet Home/project.json`. Browser saves stay in the browser. To transfer an existing composition, use **Export JSON** in the browser, then **Open project** and **Save** in the Mac app.

## Run locally

Use **Node.js 24** (specified in `.nvmrc`).

```bash
npm ci
npm run dev
```

Open the loopback URL printed by Vite, usually `http://127.0.0.1:5173/`.

For the Dinner lighting preset and the optional Blender test, see the [living room pilot and local comparison](./docs/living-room/README.md). See the [garage car refinements](./docs/garage/README.md) for the editable Blender file and export workflow. The [living furniture and terrain](./docs/lot/README.md) guide covers the current room collection and the landscaped lot. See the [Blender kitchen](./docs/kitchen/README.md) for the fit-out and local comparison. The [Blender office](./docs/office/README.md) guide covers the two workstations, cabinetry and hidden-door detail.

## Validate and build

```bash
npm test
npm run check:model
npm run build
```

`npm run check:layout` checks furniture clearances and circulation. The production build is generated in `dist/`.

## Deploy to Vercel

Import this repository with these settings:

| Setting | Value |
| --- | --- |
| Root Directory | Repository root (`./`) |
| Framework | Vite |
| Build Command | `npm run build` |
| Output Directory | `dist` |
| Node.js | 24.x |

`vercel.json` defines the framework, build command and output directory. The app uses static files and requires no environment variables.

## Model and data

`src/architecture.json` stores shared dimensions. `gerar-modelo.mjs` generates the base JSON files and a Collada architecture export:

```bash
node gerar-modelo.mjs
```

The output includes `casa-modelo.json`, `public/casa-modelo.json` and `Casa-Indaiatuba.dae`. Furniture and finish details are built as 3D geometry in the browser.

Saved decor is stored locally in each browser. Use **Export JSON** and **Open project** to transfer a composition to another device. Downloads are named `home-studio.json`.

`src/labels.ts` provides English display names for the original model objects and furniture. Internal names and storage keys remain stable so existing projects and geometry matching keep working; custom names are preserved.

The original Portuguese reference notes, measurement estimates and modeling decisions are in [LEVANTAMENTO.md](./LEVANTAMENTO.md). The development history and performance measurements are in [LEIA-ME.md](./LEIA-ME.md).

See [media devices and textiles](./docs/media/README.md) for the Blender models, the simulated TV and Echo controls, and fabric deformation.
