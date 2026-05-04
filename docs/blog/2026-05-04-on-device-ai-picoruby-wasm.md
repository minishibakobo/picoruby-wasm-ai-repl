# Chrome 内蔵 AI で PicoRuby:wasm の REPL を作って、コード生成からメモリ観察まで試した話

## 章 0: 前提知識

### PicoRuby:wasm とは

PicoRuby は組込み向けに作られた軽量な Ruby 実装で、もとは Raspberry Pi Pico などの小さなマイコン用に設計されています。これを WebAssembly にビルドした picoruby-wasm を使うと、ブラウザ上で Ruby のコードがそのまま動きます。MRI Ruby と完全互換ではなく、`Hash#fetch` や `String#reverse`、inline rescue、`defined?` などが省かれています。記述する側はその制約を意識する必要があります。

### Chrome 内蔵 LanguageModel API (Gemini Nano)

Chrome 138 以降、ブラウザ内蔵の on-device LLM である Gemini Nano が `window.LanguageModel` という JS API として利用できるようになりました。`chrome://flags/#prompt-api-for-gemini-nano` を Enabled にし、`chrome://flags/#optimization-guide-on-device-model` を `Enabled BypassPerfRequirement` にした上で、コンポーネントを更新するとモデルがダウンロードされます。

```js
const session = await LanguageModel.create({
  initialPrompts: [{role: 'system', content: '...'}],
  temperature: 0.2, topK: 1
});
const reader = session.promptStreaming('hello').getReader();
```

クラウドへ通信せずに、完全にローカルで text 生成ができるのが特徴です。サイズは数 GB クラスの小型モデルで、能力はクラウドの大型モデルとは比較になりません。

### 本記事の構成

picoruby-wasm + Chrome 内蔵 LanguageModel を組み合わせた REPL を作り、AI 生成コードを editor に流し込んで実行する仕組み(章 1)、その手法の限界の言語化(章 2)、そこから「観察+言語化なら向くのでは」という仮説への転換(章 3)、その仮説を検証する Memory Inspector の実装(章 4)、評価(章 5)、次の山(章 6)、という構成で進めます。
