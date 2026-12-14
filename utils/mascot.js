// 首页吉祥物：内置图集的逐帧播放器
// AIUI 0.22 之前没有 WebGL，画不出实时三维，所以动画在离线阶段烘焙成图集，这里只负责按序贴图。
// 图集由 baiba-mascot/render.py 生成：10 列，每格 128 像素，共 93 帧，取自模型自带的 15.37 秒待机循环。

export const MASCOT = {
  url: '/assets/mascot-atlas.png',
  tile: 128,
  cols: 8,
  rows: 7,
  frames: 53,
  size: 156, // 画布边长，也是绘制尺寸
  frameMs: 66, // 53 帧 × 66 毫秒 ≈ 3.5 秒一轮，与原动画的 3.53 秒基本一致
  bobMs: 2400,
  bobPx: 2,
  swayMs: 3700,
  swayPx: 1
}

// 按经过的毫秒数取当前帧号
export function mascotFrameAt(elapsedMs) {
  const i = Math.floor(elapsedMs / MASCOT.frameMs)
  return ((i % MASCOT.frames) + MASCOT.frames) % MASCOT.frames
}

// 叠在帧序列之上的程序化浮动：图集里的姿态太轻微，靠这层给它"活着"的感觉。
// 两个周期取互质数，避免上下和左右同步成一条斜线。
export function mascotOffsetAt(elapsedMs) {
  const dy = Math.sin((elapsedMs / MASCOT.bobMs) * Math.PI * 2) * MASCOT.bobPx
  const dx = Math.cos((elapsedMs / MASCOT.swayMs) * Math.PI * 2) * MASCOT.swayPx
  return { dx: dx, dy: dy }
}

// 加载图集；失败返回 null，页面保留文字兜底
export async function loadMascotAtlas() {
  if (typeof fetch !== 'function' || typeof createImageBitmap !== 'function') return null
  const candidates = [MASCOT.url, 'assets/mascot-atlas.png', './assets/mascot-atlas.png']
  for (let i = 0; i < candidates.length; i++) {
    try {
      const res = await fetch(candidates[i])
      if (!res || !res.ok) continue
      const blob = await res.blob()
      return await createImageBitmap(blob)
    } catch (e) {
      // 换下一个写法再试
    }
  }
  return null
}

// 画一帧。size 是画布边长（正方形），offset 是浮动位移
export function drawMascot(ctx, bitmap, frameIndex, size, offset) {
  if (!ctx || !bitmap) return
  const col = frameIndex % MASCOT.cols
  const row = Math.floor(frameIndex / MASCOT.cols)
  const dx = offset ? offset.dx : 0
  const dy = offset ? offset.dy : 0

  ctx.clearRect(0, 0, size, size)
  ctx.save()
  ctx.translate(dx, dy)
  ctx.drawImage(
    bitmap,
    col * MASCOT.tile,
    row * MASCOT.tile,
    MASCOT.tile,
    MASCOT.tile,
    0,
    0,
    size,
    size
  )
  ctx.restore()

  // 页面 canvas 走命令队列，必须 flush 才真正提交
  if (typeof ctx.flush === 'function') {
    ctx.flush()
  }
}
