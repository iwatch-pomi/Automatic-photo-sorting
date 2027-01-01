# App Store 掲載素材

- `metadata.txt` … アプリ名・サブタイトル・キーワード・説明文など
- `photos.mjs` … 画面内で使う板書風サンプル写真の生成
- `ui.mjs` … アプリ画面の再現（コードの寸法・色・文言をもとにしたもの）と共通のスタイル
- `slides.mjs` … iPhone用6枚。`out/`（6.9インチ 1320×2868）と `out63/`（6.3インチ 1206×2622）
- `slides-ipad.mjs` … iPad用6枚。`outpad/`（13インチ 2064×2752）

```sh
npm i playwright-core @fontsource/{noto-sans-jp,line-seed-jp,inter,yomogi}
mkdir -p photos out && cp ../ClassSnap/Assets.xcassets/AppIcon.appiconset/AppIcon.png icon.png
CH=<chrome-headless-shell のパス> node photos.mjs && CH=<同上> node slides.mjs && CH=<同上> node slides-ipad.mjs
```

`slides.mjs` の `x数字`（例: `x34`）は、支給された実写素材 `px/image数字.jpg` を指す。素材の配布条件があるためリポジトリには含めない。
