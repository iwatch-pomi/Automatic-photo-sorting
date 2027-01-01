# App Store 掲載素材

- `metadata.txt` … アプリ名・サブタイトル・キーワード・説明文など
- `photos.mjs` … 画面内で使う板書風サンプル写真の生成
- `slides.mjs` … ストア画像6枚（1320×2868）の生成。アプリ画面はコードをもとに再現したもの

```sh
npm i playwright-core @fontsource/{noto-sans-jp,line-seed-jp,inter,yomogi}
mkdir -p photos out && cp ../ClassSnap/Assets.xcassets/AppIcon.appiconset/AppIcon.png icon.png
CH=<chrome-headless-shell のパス> node photos.mjs && CH=<同上> node slides.mjs   # out/ に出力
```
