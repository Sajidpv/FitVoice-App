// Loads the speech engine and its models, then the Dart detector
// (lib/.../voice/voice_worker_main.dart). Everything runs in the browser; no
// audio is sent anywhere.
const version = self.location.search;

// Sound that arrives while loading is of no use, but settings are.
const early = [];
self.onmessage = (event) => {
  if (event.data.type !== 'audio') early.push(event);
};

const load = async (name) => {
  const response = await fetch(name + version);
  if (!response.ok) throw new Error(name + ': ' + response.status);
  return new Uint8Array(await response.arrayBuffer());
};

(async () => {
  try {
    importScripts('engine.js' + version);
    const names = [
      'encoder.onnx', 'decoder.onnx', 'joiner.onnx', 'vad.onnx',
      'tokens.txt', 'keywords.txt',
    ];
    const [engine, ...files] = await Promise.all([
      SherpaOnnx({ locateFile: () => 'engine.wasm' + version }),
      ...names.map(load),
    ]);
    engine.FS_createPath('/', 'voice', true, true);
    names.forEach((name, i) =>
      engine.FS_createDataFile('/voice', name, files[i], true, false, true));
    self.Module = engine;
    importScripts('detector.js' + version);
    early.forEach((event) => self.onmessage(event));
  } catch (error) {
    console.error('Voice control could not start:', error);
    self.postMessage({ type: 'failed' });
  }
})();
