// AIUI Canvas 2D 实拍线稿与空间轨迹叠加渲染器
import { resolveStepOverlay, computeSobelEdgeGreen } from './spatial.js'

const ROKID_GREEN = '#40ff5e'

// 把拍照得到的 ArrayBuffer 解码并提取为单色绿边缘线稿 ImageData（失败返回 null）
export async function buildPhotoEdgeLayer(ctx, photo, width, height) {
  if (!ctx || !photo || !photo.data) return null
  if (typeof Blob === 'undefined' || typeof createImageBitmap !== 'function') {
    return null
  }

  let bitmap = null
  try {
    const blob = new Blob([photo.data], { type: photo.mimeType || 'image/jpeg' })
    try {
      bitmap = await createImageBitmap(blob, {
        resizeWidth: width,
        resizeHeight: height
      })
    } catch (e) {
      bitmap = await createImageBitmap(blob)
    }

    ctx.clearRect(0, 0, width, height)
    ctx.drawImage(bitmap, 0, 0, width, height)
    const srcImg = ctx.getImageData(0, 0, width, height)
    const edgePixels = computeSobelEdgeGreen(srcImg.data, width, height)
    const outImg = ctx.createImageData(width, height)
    outImg.data.set(edgePixels)
    return outImg
  } catch (e) {
    return null
  } finally {
    if (bitmap && typeof bitmap.close === 'function') {
      try {
        bitmap.close()
      } catch (e) {}
    }
  }
}

// 绘制程序化 3D 透视桌面线稿底图（用于示例模式或无实拍底图降级）
function drawDeskWireframe(ctx, w, h) {
  ctx.fillStyle = '#000000'
  ctx.fillRect(0, 0, w, h)

  // 透视桌面梯形外框
  const topLeftX = Math.round(w * 0.14)
  const topRightX = Math.round(w * 0.86)
  const topY = Math.round(h * 0.18)
  const botLeftX = Math.round(w * 0.04)
  const botRightX = Math.round(w * 0.96)
  const botY = Math.round(h * 0.93)

  ctx.save()
  ctx.strokeStyle = 'rgba(64, 255, 94, 0.30)'
  ctx.lineWidth = 1
  ctx.beginPath()
  ctx.moveTo(topLeftX, topY)
  ctx.lineTo(topRightX, topY)
  ctx.lineTo(botRightX, botY)
  ctx.lineTo(botLeftX, botY)
  ctx.closePath()
  ctx.stroke()

  // 透视经纬网格线
  ctx.strokeStyle = 'rgba(64, 255, 94, 0.12)'
  for (let i = 1; i <= 2; i++) {
    const t = i / 3
    const gy = Math.round(topY + (botY - topY) * t)
    const lx = Math.round(topLeftX + (botLeftX - topLeftX) * t)
    const rx = Math.round(topRightX + (botRightX - topRightX) * t)
    ctx.beginPath()
    ctx.moveTo(lx, gy)
    ctx.lineTo(rx, gy)
    ctx.stroke()

    const tx = Math.round(topLeftX + (topRightX - topLeftX) * t)
    const bx = Math.round(botLeftX + (botRightX - botLeftX) * t)
    ctx.beginPath()
    ctx.moveTo(tx, topY)
    ctx.lineTo(bx, botY)
    ctx.stroke()
  }

  // 示意桌面物体线稿轮廓：中央书本/纸张堆 + 右侧水杯
  ctx.strokeStyle = 'rgba(64, 255, 94, 0.24)'
  ctx.strokeRect(Math.round(w * 0.38), Math.round(h * 0.44), Math.round(w * 0.22), Math.round(h * 0.18))
  ctx.strokeRect(Math.round(w * 0.40), Math.round(h * 0.46), Math.round(w * 0.18), Math.round(h * 0.14))

  ctx.beginPath()
  ctx.arc(Math.round(w * 0.77), Math.round(h * 0.54), Math.round(w * 0.055), 0, Math.PI * 2)
  ctx.stroke()
  ctx.restore()
}

// 绘制四角 L 型 AR 识别框
function drawCornerBox(ctx, box, w, h, options) {
  const x = Math.round(box.x1 * w)
  const y = Math.round(box.y1 * h)
  const bw = Math.max(18, Math.round((box.x2 - box.x1) * w))
  const bh = Math.max(16, Math.round((box.y2 - box.y1) * h))
  const corner = Math.min(9, Math.floor(Math.min(bw, bh) * 0.28))

  ctx.save()
  if (options.fill) {
    ctx.fillStyle = options.fill
    ctx.fillRect(x, y, bw, bh)
  }

  if (options.dashed) {
    ctx.setLineDash([4, 3])
    ctx.strokeStyle = options.stroke || ROKID_GREEN
    ctx.lineWidth = 1.2
    ctx.strokeRect(x, y, bw, bh)
    ctx.setLineDash([])
  } else {
    // 细全框 + 加粗四角括号
    ctx.strokeStyle = 'rgba(64, 255, 94, 0.36)'
    ctx.lineWidth = 1
    ctx.strokeRect(x, y, bw, bh)

    ctx.strokeStyle = options.stroke || ROKID_GREEN
    ctx.lineWidth = 2
    ctx.beginPath()
    // 左上
    ctx.moveTo(x, y + corner)
    ctx.lineTo(x, y)
    ctx.lineTo(x + corner, y)
    // 右上
    ctx.moveTo(x + bw - corner, y)
    ctx.lineTo(x + bw, y)
    ctx.lineTo(x + bw, y + corner)
    // 右下
    ctx.moveTo(x + bw, y + bh - corner)
    ctx.lineTo(x + bw, y + bh)
    ctx.lineTo(x + bw - corner, y + bh)
    // 左下
    ctx.moveTo(x + corner, y + bh)
    ctx.lineTo(x, y + bh)
    ctx.lineTo(x, y + bh - corner)
    ctx.stroke()
  }

  if (options.tag) {
    const tagY = y > 14 ? y - 3 : y + bh + 10
    ctx.font = 'bold 9px sans-serif'
    ctx.fillStyle = ROKID_GREEN
    ctx.fillText(options.tag, x + 2, tagY)
  }
  ctx.restore()
}

// 绘制弧形贝塞尔搬运动线与终点准星
function drawTrajectoryArc(ctx, overlay, w, h) {
  const sx = overlay.startPt.x * w
  const sy = overlay.startPt.y * h
  const cx = overlay.ctrlPt.x * w
  const cy = overlay.ctrlPt.y * h
  const ex = overlay.endPt.x * w
  const ey = overlay.endPt.y * h

  ctx.save()
  // 外层柔光轨迹
  ctx.strokeStyle = 'rgba(64, 255, 94, 0.35)'
  ctx.lineWidth = 4
  ctx.beginPath()
  ctx.moveTo(sx, sy)
  ctx.quadraticCurveTo(cx, cy, ex, ey)
  ctx.stroke()

  // 核心高亮轨迹
  ctx.strokeStyle = ROKID_GREEN
  ctx.lineWidth = 1.8
  ctx.setLineDash([5, 3])
  ctx.beginPath()
  ctx.moveTo(sx, sy)
  ctx.quadraticCurveTo(cx, cy, ex, ey)
  ctx.stroke()
  ctx.setLineDash([])

  // 起点圆点
  ctx.fillStyle = ROKID_GREEN
  ctx.beginPath()
  ctx.arc(sx, sy, 3.2, 0, Math.PI * 2)
  ctx.fill()

  // 终点切线方向计算并绘制锐利箭头
  const tx = ex - cx
  const ty = ey - cy
  const angle = Math.atan2(ty, tx)
  const headLen = 8
  ctx.fillStyle = ROKID_GREEN
  ctx.beginPath()
  ctx.moveTo(ex, ey)
  ctx.lineTo(
    ex - headLen * Math.cos(angle - Math.PI / 6),
    ey - headLen * Math.sin(angle - Math.PI / 6)
  )
  ctx.lineTo(
    ex - headLen * Math.cos(angle + Math.PI / 6),
    ey - headLen * Math.sin(angle + Math.PI / 6)
  )
  ctx.closePath()
  ctx.fill()

  // 终点双环脉冲靶心
  ctx.strokeStyle = ROKID_GREEN
  ctx.lineWidth = 1.2
  ctx.beginPath()
  ctx.arc(ex, ey, 7, 0, Math.PI * 2)
  ctx.stroke()
  ctx.restore()
}

// 绘制原位归拢双环聚焦准星
function drawAlignReticle(ctx, overlay, w, h) {
  const cx = overlay.startPt.x * w
  const cy = overlay.startPt.y * h

  ctx.save()
  ctx.strokeStyle = ROKID_GREEN
  ctx.lineWidth = 1.5
  ctx.beginPath()
  ctx.arc(cx, cy, 14, 0, Math.PI * 2)
  ctx.stroke()

  ctx.setLineDash([3, 3])
  ctx.beginPath()
  ctx.arc(cx, cy, 22, 0, Math.PI * 2)
  ctx.stroke()
  ctx.setLineDash([])

  // 四个向内收拢的短箭头指示
  const offsets = [
    [0, -1],
    [1, 0],
    [0, 1],
    [-1, 0]
  ]
  ctx.beginPath()
  for (let i = 0; i < offsets.length; i++) {
    const ox = offsets[i][0]
    const oy = offsets[i][1]
    ctx.moveTo(cx + ox * 26, cy + oy * 26)
    ctx.lineTo(cx + ox * 16, cy + oy * 16)
  }
  ctx.stroke()
  ctx.restore()
}

// 主渲染入口：合成实拍线稿底图 + AR 空间物体框 + 轨迹箭头
export function renderArScene(ctx, width, height, options) {
  if (!ctx) return resolveStepOverlay(options && options.step)
  const opts = options || {}
  const overlay = resolveStepOverlay(opts.step)

  if (opts.edgeLayer) {
    ctx.putImageData(opts.edgeLayer, 0, 0)
    // 叠加一层极轻暗绿暗角压暗背景，突出前景 AR 矢量线
    ctx.fillStyle = 'rgba(0, 0, 0, 0.28)'
    ctx.fillRect(0, 0, width, height)
  } else {
    drawDeskWireframe(ctx, width, height)
  }

  // 外框光学 HUD 刻度
  ctx.save()
  ctx.strokeStyle = 'rgba(64, 255, 94, 0.42)'
  ctx.lineWidth = 1
  ctx.strokeRect(0.5, 0.5, width - 1, height - 1)

  ctx.font = '9px monospace'
  ctx.fillStyle = 'rgba(64, 255, 94, 0.68)'
  ctx.fillText(opts.edgeLayer ? 'LIVE EDGE · AR' : 'SIM WIREFRAME · AR', 6, 11)
  ctx.restore()

  if (overlay.mode === 'move') {
    if (overlay.targetBox) {
      drawCornerBox(ctx, overlay.targetBox, width, height, {
        dashed: true,
        fill: 'rgba(64, 255, 94, 0.10)',
        tag: '落点'
      })
    }
    if (overlay.sourceBox) {
      drawCornerBox(ctx, overlay.sourceBox, width, height, {
        dashed: false,
        fill: 'rgba(64, 255, 94, 0.18)',
        tag: '目标物'
      })
    }
    drawTrajectoryArc(ctx, overlay, width, height)
  } else if (overlay.mode === 'align' && overlay.sourceBox) {
    drawCornerBox(ctx, overlay.sourceBox, width, height, {
      dashed: false,
      fill: 'rgba(64, 255, 94, 0.16)',
      tag: '归拢区'
    })
    drawAlignReticle(ctx, overlay, width, height)
  }

  if (typeof ctx.flush === 'function') {
    ctx.flush()
  }
  return overlay
}
