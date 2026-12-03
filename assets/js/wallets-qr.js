/* Pure-JS ISO/IEC 18004 QR Code Generator (Byte Mode, ECC Level M, Versions 1-14)
 * Original implementation for Al-Jahfali Digital Solutions — zero external dependencies.
 */
(function (window) {
  'use strict';

  // GF(256) lookup tables for primitive polynomial x^8 + x^4 + x^3 + x^2 + 1 (0x11d)
  const EXP = new Uint8Array(512);
  const LOG = new Uint8Array(256);
  (function initGF() {
    let x = 1;
    for (let i = 0; i < 255; i++) {
      EXP[i] = x;
      LOG[x] = i;
      x <<= 1;
      if (x & 0x100) x ^= 0x11d;
    }
    for (let i = 255; i < 512; i++) EXP[i] = EXP[i - 255];
  })();

  function gfMul(a, b) {
    return a === 0 || b === 0 ? 0 : EXP[LOG[a] + LOG[b]];
  }

  function rsGeneratorPoly(degree) {
    let poly = [1];
    for (let i = 0; i < degree; i++) {
      const next = new Array(poly.length + 1).fill(0);
      const factor = EXP[i];
      for (let j = 0; j < poly.length; j++) {
        next[j] ^= poly[j];
        next[j + 1] ^= gfMul(poly[j], factor);
      }
      poly = next;
    }
    return poly;
  }

  function rsComputeRemainder(data, ecCount) {
    const gen = rsGeneratorPoly(ecCount);
    const rem = new Uint8Array(ecCount);
    for (let i = 0; i < data.length; i++) {
      const factor = data[i] ^ rem[0];
      for (let j = 0; j < ecCount - 1; j++) rem[j] = rem[j + 1];
      rem[ecCount - 1] = 0;
      if (factor !== 0) {
        for (let j = 0; j < ecCount; j++) {
          rem[j] ^= gfMul(gen[j + 1], factor);
        }
      }
    }
    return rem;
  }

  // Version specs for Error Correction Level M (ISO/IEC 18004 Table 9)
  // [version, totalDataCodewords, ecPerBlock, g1Blocks, g1Data, g2Blocks, g2Data, alignCoords]
  const SPECS_M = [
    null,
    [1, 16, 10, 1, 16, 0, 0, []],
    [2, 28, 16, 1, 28, 0, 0, [6, 18]],
    [3, 44, 26, 1, 44, 0, 0, [6, 22]],
    [4, 64, 18, 2, 32, 0, 0, [6, 26]],
    [5, 86, 24, 2, 43, 0, 0, [6, 30]],
    [6, 108, 16, 4, 27, 0, 0, [6, 34]],
    [7, 124, 18, 4, 31, 0, 0, [6, 22, 38]],
    [8, 154, 22, 2, 38, 2, 39, [6, 24, 42]],
    [9, 182, 22, 3, 36, 2, 37, [6, 26, 46]],
    [10, 216, 26, 4, 43, 1, 44, [6, 28, 50]],
    [11, 254, 30, 1, 50, 4, 51, [6, 30, 54]],
    [12, 290, 22, 6, 36, 2, 37, [6, 32, 58]],
    [13, 334, 22, 8, 37, 1, 38, [6, 34, 62]],
    [14, 365, 24, 4, 40, 5, 41, [6, 26, 46, 66]],
    [15, 415, 24, 5, 41, 5, 42, [6, 26, 48, 70]],
    [16, 453, 28, 7, 45, 3, 46, [6, 26, 50, 74]],
    [17, 507, 28, 10, 46, 1, 47, [6, 30, 54, 78]],
    [18, 563, 26, 9, 43, 4, 44, [6, 30, 56, 82]],
    [19, 627, 26, 3, 44, 11, 45, [6, 30, 58, 86]],
    [20, 669, 26, 3, 41, 13, 42, [6, 34, 62, 90]]
  ];

  // Extended Level L specs for very long portable URLs (ISO/IEC 18004 Table 9, ECC Level L format bits = 01)
  const SPECS_L = [
    [20, 861, 28, 3, 107, 5, 108, [6, 34, 62, 90]],
    [25, 1276, 26, 8, 106, 4, 107, [6, 32, 58, 84, 110]],
    [28, 1531, 30, 3, 117, 10, 118, [6, 26, 50, 74, 98, 122]],
    [30, 1735, 30, 5, 115, 10, 116, [6, 26, 52, 78, 104, 130]]
  ];

  function toUtf8Bytes(str) {
    if (typeof TextEncoder !== 'undefined') {
      return Array.from(new TextEncoder().encode(str));
    }
    const encoded = unescape(encodeURIComponent(str));
    const bytes = [];
    for (let i = 0; i < encoded.length; i++) bytes.push(encoded.charCodeAt(i));
    return bytes;
  }

  function chooseSpec(byteLen) {
    for (let v = 1; v < SPECS_M.length; v++) {
      const charCountBits = v <= 9 ? 8 : 16;
      const capacityBits = SPECS_M[v][1] * 8;
      if (4 + charCountBits + byteLen * 8 <= capacityBits) {
        return { spec: SPECS_M[v], eccBits: 0b00 };
      }
    }
    for (let i = 0; i < SPECS_L.length; i++) {
      const spec = SPECS_L[i];
      const capacityBits = spec[1] * 8;
      if (4 + 16 + byteLen * 8 <= capacityBits) {
        return { spec, eccBits: 0b01 };
      }
    }
    throw new Error('النص أطول من السعة المدعومة لباركود QR.');
  }

  function buildCodewords(bytes, spec) {
    const [version, totalData, ecPerBlock, g1Blocks, g1Data, g2Blocks, g2Data] = spec;
    const bits = [];
    function pushBits(val, len) {
      for (let i = len - 1; i >= 0; i--) bits.push((val >>> i) & 1);
    }
    // Mode indicator: Byte (0100)
    pushBits(0b0100, 4);
    // Character count indicator
    pushBits(bytes.length, version <= 9 ? 8 : 16);
    for (let i = 0; i < bytes.length; i++) pushBits(bytes[i], 8);
    // Terminator (up to 4 zeros)
    const maxBits = totalData * 8;
    const term = Math.min(4, maxBits - bits.length);
    for (let i = 0; i < term; i++) bits.push(0);
    // Pad to byte boundary
    while (bits.length % 8 !== 0) bits.push(0);
    // Convert to bytes
    const data = [];
    for (let i = 0; i < bits.length; i += 8) {
      let b = 0;
      for (let j = 0; j < 8; j++) b = (b << 1) | bits[i + j];
      data.push(b);
    }
    // Pad bytes 0xEC, 0x11
    let padToggle = 0;
    while (data.length < totalData) {
      data.push(padToggle ? 0x11 : 0xec);
      padToggle ^= 1;
    }
    // Split into RS blocks
    const blocks = [];
    let offset = 0;
    for (let i = 0; i < g1Blocks; i++) {
      const slice = data.slice(offset, offset + g1Data);
      offset += g1Data;
      blocks.push({ data: slice, ec: rsComputeRemainder(slice, ecPerBlock) });
    }
    for (let i = 0; i < g2Blocks; i++) {
      const slice = data.slice(offset, offset + g2Data);
      offset += g2Data;
      blocks.push({ data: slice, ec: rsComputeRemainder(slice, ecPerBlock) });
    }
    // Interleave data codewords, then EC codewords
    const out = [];
    const maxDataLen = Math.max(g1Data, g2Data);
    for (let i = 0; i < maxDataLen; i++) {
      for (let b = 0; b < blocks.length; b++) {
        if (i < blocks[b].data.length) out.push(blocks[b].data[i]);
      }
    }
    for (let i = 0; i < ecPerBlock; i++) {
      for (let b = 0; b < blocks.length; b++) {
        out.push(blocks[b].ec[i]);
      }
    }
    return out;
  }

  function makeGrid(size, fill) {
    return Array.from({ length: size }, () => new Array(size).fill(fill));
  }

  function drawFunctionPatterns(spec) {
    const version = spec[0];
    const size = version * 4 + 17;
    const modules = makeGrid(size, false);
    const isFunc = makeGrid(size, false);

    function setFunc(r, c, dark) {
      if (r < 0 || r >= size || c < 0 || c >= size) return;
      modules[r][c] = dark;
      isFunc[r][c] = true;
    }

    function drawFinder(top, left) {
      for (let dr = -1; dr <= 7; dr++) {
        for (let dc = -1; dc <= 7; dc++) {
          const r = top + dr;
          const c = left + dc;
          if (r < 0 || r >= size || c < 0 || c >= size) continue;
          const dist = Math.max(Math.abs(dr - 3), Math.abs(dc - 3));
          const dark = dist !== 2 && dist !== 4;
          setFunc(r, c, dark);
        }
      }
    }

    drawFinder(0, 0);
    drawFinder(0, size - 7);
    drawFinder(size - 7, 0);

    // Timing patterns
    for (let i = 8; i < size - 8; i++) {
      setFunc(6, i, i % 2 === 0);
      setFunc(i, 6, i % 2 === 0);
    }

    // Alignment patterns
    const coords = spec[7];
    for (let i = 0; i < coords.length; i++) {
      for (let j = 0; j < coords.length; j++) {
        const cr = coords[i];
        const cc = coords[j];
        if ((i === 0 && j === 0) || (i === 0 && j === coords.length - 1) || (i === coords.length - 1 && j === 0)) {
          continue;
        }
        for (let dr = -2; dr <= 2; dr++) {
          for (let dc = -2; dc <= 2; dc++) {
            const dist = Math.max(Math.abs(dr), Math.abs(dc));
            setFunc(cr + dr, cc + dc, dist !== 1);
          }
        }
      }
    }

    // Reserve format info areas + fixed dark module
    for (let i = 0; i <= 8; i++) {
      if (i !== 6) {
        setFunc(8, i, false);
        setFunc(i, 8, false);
      }
    }
    for (let i = 0; i < 8; i++) {
      setFunc(8, size - 1 - i, false);
    }
    for (let i = 0; i < 7; i++) {
      setFunc(size - 1 - i, 8, false);
    }
    setFunc(size - 8, 8, true);

    // Version info for version >= 7
    if (version >= 7) {
      let rem = version;
      for (let i = 0; i < 12; i++) {
        rem = (rem << 1) ^ ((rem >>> 11) * 0x1f25);
      }
      const bits = (version << 12) | rem;
      for (let i = 0; i < 18; i++) {
        const dark = ((bits >>> i) & 1) === 1;
        const a = size - 11 + (i % 3);
        const b = Math.floor(i / 3);
        setFunc(a, b, dark);
        setFunc(b, a, dark);
      }
    }

    return { size, modules, isFunc };
  }

  function placeData(modules, isFunc, codewords) {
    const size = modules.length;
    let bitIdx = 0;
    const totalBits = codewords.length * 8;
    let upward = true;
    for (let right = size - 1; right >= 1; right -= 2) {
      if (right === 6) right = 5;
      for (let vert = 0; vert < size; vert++) {
        const r = upward ? size - 1 - vert : vert;
        for (let j = 0; j < 2; j++) {
          const c = right - j;
          if (!isFunc[r][c]) {
            let dark = false;
            if (bitIdx < totalBits) {
              dark = ((codewords[bitIdx >>> 3] >>> (7 - (bitIdx & 7))) & 1) === 1;
              bitIdx++;
            }
            modules[r][c] = dark;
          }
        }
      }
      upward = !upward;
    }
  }

  function maskCondition(mask, r, c) {
    switch (mask) {
      case 0: return (r + c) % 2 === 0;
      case 1: return r % 2 === 0;
      case 2: return c % 3 === 0;
      case 3: return (r + c) % 3 === 0;
      case 4: return (Math.floor(r / 2) + Math.floor(c / 3)) % 2 === 0;
      case 5: return ((r * c) % 2) + ((r * c) % 3) === 0;
      case 6: return (((r * c) % 2) + ((r * c) % 3)) % 2 === 0;
      case 7: return (((r + c) % 2) + ((r * c) % 3)) % 2 === 0;
      default: return false;
    }
  }

  function drawFormatBits(modules, mask, eccBits) {
    const size = modules.length;
    const data = ((eccBits & 0b11) << 3) | mask;
    let rem = data;
    for (let i = 0; i < 10; i++) {
      rem = (rem << 1) ^ ((rem >>> 9) * 0x537);
    }
    const bits = ((data << 10) | rem) ^ 0x5412;

    for (let i = 0; i <= 5; i++) modules[8][i] = ((bits >>> (14 - i)) & 1) === 1;
    modules[8][7] = ((bits >>> 8) & 1) === 1;
    modules[8][8] = ((bits >>> 7) & 1) === 1;
    modules[7][8] = ((bits >>> 6) & 1) === 1;
    for (let i = 0; i <= 5; i++) modules[5 - i][8] = ((bits >>> (5 - i)) & 1) === 1;

    for (let i = 0; i < 8; i++) modules[8][size - 1 - i] = ((bits >>> i) & 1) === 1;
    for (let i = 0; i < 7; i++) modules[size - 1 - i][8] = ((bits >>> (14 - i)) & 1) === 1;
  }

  function penaltyScore(modules) {
    const n = modules.length;
    let score = 0;

    // Rule 1: 5+ same-color consecutive modules in row/col
    for (let r = 0; r < n; r++) {
      let runLen = 1;
      for (let c = 1; c < n; c++) {
        if (modules[r][c] === modules[r][c - 1]) {
          runLen++;
          if (runLen === 5) score += 3;
          else if (runLen > 5) score += 1;
        } else {
          runLen = 1;
        }
      }
    }
    for (let c = 0; c < n; c++) {
      let runLen = 1;
      for (let r = 1; r < n; r++) {
        if (modules[r][c] === modules[r - 1][c]) {
          runLen++;
          if (runLen === 5) score += 3;
          else if (runLen > 5) score += 1;
        } else {
          runLen = 1;
        }
      }
    }

    // Rule 2: 2x2 same-color blocks
    for (let r = 0; r < n - 1; r++) {
      for (let c = 0; c < n - 1; c++) {
        const v = modules[r][c];
        if (v === modules[r][c + 1] && v === modules[r + 1][c] && v === modules[r + 1][c + 1]) {
          score += 3;
        }
      }
    }

    // Rule 3: finder-like 1:1:3:1:1 patterns
    function countFinderLike(getBit) {
      let hits = 0;
      for (let i = 0; i <= n - 11; i++) {
        const p1 = getBit(i) && !getBit(i + 1) && getBit(i + 2) && getBit(i + 3) && getBit(i + 4) && !getBit(i + 5) && getBit(i + 6) && !getBit(i + 7) && !getBit(i + 8) && !getBit(i + 9) && !getBit(i + 10);
        const p2 = !getBit(i) && !getBit(i + 1) && !getBit(i + 2) && !getBit(i + 3) && getBit(i + 4) && !getBit(i + 5) && getBit(i + 6) && getBit(i + 7) && getBit(i + 8) && !getBit(i + 9) && getBit(i + 10);
        if (p1 || p2) hits++;
      }
      return hits;
    }
    for (let r = 0; r < n; r++) score += 40 * countFinderLike(c => modules[r][c]);
    for (let c = 0; c < n; c++) score += 40 * countFinderLike(r => modules[r][c]);

    // Rule 4: dark module balance
    let darkCount = 0;
    for (let r = 0; r < n; r++) {
      for (let c = 0; c < n; c++) if (modules[r][c]) darkCount++;
    }
    const pct = (darkCount * 100) / (n * n);
    const dev = Math.floor(Math.abs(pct - 50) / 5);
    score += dev * 10;

    return score;
  }

  function encode(text) {
    const str = String(text || '');
    const bytes = toUtf8Bytes(str);
    const chosen = chooseSpec(bytes.length);
    const version = chosen.spec[0];
    const codewords = buildCodewords(bytes, chosen.spec);
    const base = drawFunctionPatterns(chosen.spec);
    placeData(base.modules, base.isFunc, codewords);

    let bestMask = 0;
    let bestScore = Infinity;
    let bestModules = null;

    for (let mask = 0; mask < 8; mask++) {
      const candidate = base.modules.map(row => row.slice());
      for (let r = 0; r < base.size; r++) {
        for (let c = 0; c < base.size; c++) {
          if (!base.isFunc[r][c] && maskCondition(mask, r, c)) {
            candidate[r][c] = !candidate[r][c];
          }
        }
      }
      drawFormatBits(candidate, mask, chosen.eccBits);
      const score = penaltyScore(candidate);
      if (score < bestScore) {
        bestScore = score;
        bestMask = mask;
        bestModules = candidate;
      }
    }

    return {
      version,
      mask: bestMask,
      size: base.size,
      modules: bestModules
    };
  }

  function toSVG(text, options) {
    const opts = Object.assign({
      size: 240,
      margin: 4,
      darkColor: '#064e83',
      lightColor: '#ffffff',
      ariaLabel: 'رمز QR للدفع الموحد'
    }, options || {});
    const qr = encode(text);
    const total = qr.size + opts.margin * 2;
    const parts = [];
    for (let r = 0; r < qr.size; r++) {
      for (let c = 0; c < qr.size; c++) {
        if (qr.modules[r][c]) {
          parts.push(`M${c + opts.margin},${r + opts.margin}h1v1h-1z`);
        }
      }
    }
    const label = String(opts.ariaLabel).replace(/"/g, '&quot;');
    return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${total} ${total}" width="${opts.size}" height="${opts.size}" role="img" aria-label="${label}" shape-rendering="crispEdges"><rect width="${total}" height="${total}" fill="${opts.lightColor}" rx="2"/><path d="${parts.join('')}" fill="${opts.darkColor}"/></svg>`;
  }

  function drawQRToCanvas(ctx, qr, x, y, drawSize, darkColor, lightColor) {
    const margin = 4;
    const total = qr.size + margin * 2;
    const cell = drawSize / total;
    ctx.fillStyle = lightColor || '#ffffff';
    ctx.fillRect(x, y, drawSize, drawSize);
    ctx.fillStyle = darkColor || '#064e83';
    for (let r = 0; r < qr.size; r++) {
      for (let c = 0; c < qr.size; c++) {
        if (qr.modules[r][c]) {
          const rx = Math.floor(x + (c + margin) * cell);
          const ry = Math.floor(y + (r + margin) * cell);
          const rw = Math.ceil(x + (c + margin + 1) * cell) - rx;
          const rh = Math.ceil(y + (r + margin + 1) * cell) - ry;
          ctx.fillRect(rx, ry, rw, rh);
        }
      }
    }
  }

  function roundRectPath(ctx, x, y, w, h, r) {
    ctx.beginPath();
    ctx.moveTo(x + r, y);
    ctx.arcTo(x + w, y, x + w, y + h, r);
    ctx.arcTo(x + w, y + h, x, y + h, r);
    ctx.arcTo(x, y + h, x, y, r);
    ctx.arcTo(x, y, x + w, y, r);
    ctx.closePath();
  }

  function renderQRImageDataURL(text, pixelSize, darkColor) {
    const size = pixelSize || 720;
    const canvas = window.document.createElement('canvas');
    canvas.width = size;
    canvas.height = size;
    const ctx = canvas.getContext('2d');
    const qr = encode(text);
    drawQRToCanvas(ctx, qr, 0, 0, size, darkColor || '#064e83', '#ffffff');
    return canvas.toDataURL('image/png');
  }

  function renderPosterDataURL(options) {
    const opts = options || {};
    const W = 1000;
    const H = 1320;
    const canvas = window.document.createElement('canvas');
    canvas.width = W;
    canvas.height = H;
    const ctx = canvas.getContext('2d');

    // Outer background
    ctx.fillStyle = '#f6f7fb';
    ctx.fillRect(0, 0, W, H);

    // Main white poster card
    ctx.fillStyle = '#ffffff';
    roundRectPath(ctx, 48, 48, W - 96, H - 96, 44);
    ctx.fill();
    ctx.lineWidth = 3;
    ctx.strokeStyle = '#dde6ef';
    ctx.stroke();

    // Top brand header bar
    ctx.fillStyle = '#064e83';
    roundRectPath(ctx, 48, 48, W - 96, 230, 44);
    ctx.fill();
    ctx.fillRect(48, 220, W - 96, 58);

    // Amber accent line
    ctx.fillStyle = '#f4971f';
    ctx.fillRect(48, 278, W - 96, 10);

    // Merchant title
    ctx.direction = 'rtl';
    ctx.textAlign = 'center';
    ctx.fillStyle = '#ffffff';
    ctx.font = '800 46px Cairo, Tahoma, sans-serif';
    ctx.fillText(String(opts.title || 'صفحة الدفع الموحد').slice(0, 42), W / 2, 148);

    ctx.fillStyle = '#cfe5f7';
    ctx.font = '600 26px Cairo, Tahoma, sans-serif';
    ctx.fillText(String(opts.subtitle || 'امسح الباركود لعرض جميع المحافظ والحسابات').slice(0, 56), W / 2, 212);

    // QR frame
    const qrBox = 560;
    const qrX = (W - qrBox) / 2;
    const qrY = 345;
    ctx.fillStyle = '#ffffff';
    roundRectPath(ctx, qrX - 24, qrY - 24, qrBox + 48, qrBox + 48, 32);
    ctx.fill();
    ctx.lineWidth = 4;
    ctx.strokeStyle = '#e8eff7';
    ctx.stroke();

    const qr = encode(opts.url || window.location.href);
    drawQRToCanvas(ctx, qr, qrX, qrY, qrBox, '#064e83', '#ffffff');

    // Wallet badges row
    const names = Array.isArray(opts.walletNames) ? opts.walletNames.slice(0, 6) : [];
    if (names.length) {
      ctx.fillStyle = '#242936';
      ctx.font = '700 26px Cairo, Tahoma, sans-serif';
      ctx.fillText('المحافظ والحسابات المتاحة', W / 2, 995);

      const pillText = names.join('  •  ');
      ctx.fillStyle = '#064e83';
      ctx.font = '600 24px Cairo, Tahoma, sans-serif';
      ctx.fillText(pillText, W / 2, 1048);
    }

    // Safety pill
    ctx.fillStyle = '#fff6e6';
    roundRectPath(ctx, 110, 1090, W - 220, 66, 20);
    ctx.fill();
    ctx.strokeStyle = '#f4971f';
    ctx.lineWidth = 2;
    ctx.stroke();
    ctx.fillStyle = '#7c4a03';
    ctx.font = '700 23px Cairo, Tahoma, sans-serif';
    ctx.fillText(String(opts.notice || 'تأكد من مطابقة اسم المستفيد قبل إتمام التحويل').slice(0, 60), W / 2, 1132);

    // Footer
    ctx.fillStyle = '#6b7485';
    ctx.font = '600 22px Cairo, Tahoma, sans-serif';
    ctx.fillText(String(opts.footerText || 'خدمة اجمع محافظك — الجحفلي للحلول الرقمية'), W / 2, 1222);

    return canvas.toDataURL('image/png');
  }

  window.AlJahfaliQR = Object.freeze({
    encode,
    toSVG,
    renderQRImageDataURL,
    renderPosterDataURL
  });
})(window);
