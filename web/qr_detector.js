// Local decoder for browsers without native QR detection. Load only on camera use.
(() => {
  let library;
  const loadDecoder = () => library ??= new Promise((resolve, reject) => {
    const script = document.createElement('script');
    script.src = new URL('vendor/jsqr/jsQR.js', document.baseURI).href;
    script.onload = () => resolve(window.jsQR);
    script.onerror = () => { library = undefined; reject(new Error('QR decoder unavailable')); };
    document.head.appendChild(script);
  });

  window.FleetLoadQrDetector = class {
    constructor() {
      this.canvas = document.createElement('canvas');
      this.ctx = this.canvas.getContext('2d', {willReadFrequently: true});
    }
    async detect(video) {
      if (window.BarcodeDetector && this.native !== null) {
        try {
          this.native ??= new window.BarcodeDetector({formats: ['qr_code']});
          return await this.native.detect(video);
        } catch { this.native = null; }
      }
      const decode = await loadDecoder();
      const ratio = Math.min(1, 800 / Math.max(video.videoWidth, video.videoHeight));
      const width = Math.round(video.videoWidth * ratio);
      const height = Math.round(video.videoHeight * ratio);
      if (!width || !height) return [];
      if (this.canvas.width !== width) this.canvas.width = width;
      if (this.canvas.height !== height) this.canvas.height = height;
      this.ctx.drawImage(video, 0, 0, width, height);
      const image = this.ctx.getImageData(0, 0, width, height);
      const hit = decode(image.data, width, height, {inversionAttempts: 'dontInvert'});
      return hit ? [{rawValue: hit.data}] : [];
    }
  };
})();
