-- Galaxy 聖誕盲測挑戰 · 門市旗艦互動版
-- Built with Rive GPU Radial/Linear Gradients, Feathered Additive Bloom, Clipped 3D Glass Plasma Orb,
-- ViewModel Data Binding (rml_vm_input), Variable-Weight Typography (Outfit 800 + NotoSansTC 800),
-- and embedded LINE@ QR Code ImageAsset on the Result Card.
-- Staff Rehearsal Tip: Double-tap the invisible top-right corner to preview the 12.25s Grand Prize Supernova!

type Particle = {
    x: number,
    y: number,
    vx: number,
    vy: number,
    size: number,
    life: number,
    maxLife: number,
    r: number,
    g: number,
    b: number,
    isStar: boolean,
    rot: number,
    spin: number,
}

type BokehFlake = {
    x: number,
    y: number,
    vx: number,
    vy: number,
    size: number,
    phase: number,
    layer: number, -- 1 = soft background bokeh, 2 = crisp foreground stardust
    tint: number,  -- 1 = champagne gold, 2 = galaxy ice, 3 = warm christmas rose
}

type ShockRing = {
    radius: number,
    maxRadius: number,
    life: number,
    maxLife: number,
    r: number,
    g: number,
    b: number,
    thickness: number,
}

type App = {
    config: Input<Data.CampaignConfig>?,
    outfitBold: Font?,
    cjkExtraBold: Font?,
    cjkBold: Font?,
    cjkMedium: Font?,
    qrImage: Image?,
    qrSampler: ImageSampler?,
    size: Vector,
    seed: number,

    -- Core game state
    phase: string, -- 'idle' | 'charging' | 'stealth' | 'result'
    elapsedTotal: number,
    runTime: number,
    stoppedTime: number,
    deltaTime: number,
    prizeTier: number, -- 1 = exact 12.25 (20吋摺疊行李箱), 2 = ±0.5s (筋膜槍), 3 = other (精美體驗好禮)
    isGrandPrize: boolean,
    resultAnimTime: number,
    stealthFade: number,
    orbChargePulse: number,
    flashAlpha: number,
    shakeTime: number,
    shakeMag: number,
    burstWave: number,
    lastCornerTapTime: number,
    lastTickSec: number,
    soundCounter: number,

    -- Cached shaped texts (scripted_text)
    lastClockStr: string,
    clockText: Text?,
    clockGlowText: Text?,
    clockSizePx: number,
    headerTitleText: Text?,
    storeNoteText: Text?,
    ctaButtonText: Text?,
    resultBadgeText: Text?,
    resultPrizeTitleText: Text?,
    resultPrizeSubText: Text?,
    resultDeltaText: Text?,
    qrCaptionText: Text?,
    textDirty: boolean,
    lastLayoutKey: number,

    -- Reusable paths & GPU paints
    unitCircle: Path,
    starPath: Path,
    fillPaint: Paint,
    addFillPaint: Paint,
    strokePaint: Paint,
    glowStrokePaint: Paint,
    particles: { Particle },
    bokeh: { BokehFlake },
    rings: { ShockRing },
}

local MAX_PARTICLES = 380
local BOKEH_COUNT = 56

local function rand(self: App): number
    self.seed = (self.seed * 1664525 + 1013904223) % 4294967296
    return self.seed / 4294967296
end

local function targetSecondsOf(self: App): number
    local cfg = self.config
    if cfg ~= nil and cfg.targetSeconds ~= nil then
        return cfg.targetSeconds.value
    end
    return 12.25
end

local function hideAtSecondsOf(self: App): number
    local cfg = self.config
    if cfg ~= nil and cfg.hideAtSeconds ~= nil then
        return cfg.hideAtSeconds.value
    end
    return 3.0
end

local function nearToleranceOf(self: App): number
    local cfg = self.config
    if cfg ~= nil and cfg.tolerance ~= nil then
        return cfg.tolerance.value
    end
    return 0.05
end

-- Fires a sound & stats cue via ViewModel data binding:
-- 1 = charge start, 2 = 1s/2s watch tick, 3 = 3s stealth vanish,
-- 5 = exact 12.25 grand prize, 7 = ±0.5s second prize, 6 = other gift
local function emitSound(self: App, cue: number)
    local cfg = self.config
    if cfg ~= nil and cfg.soundCue ~= nil and cfg.soundSeq ~= nil then
        self.soundCounter += 1
        cfg.soundCue.value = cue
        cfg.soundSeq.value = self.soundCounter
    end
end

local function buildUnitCircle(): Path
    local p = Path.new()
    local k = 0.5522847498
    p:moveTo(Vector.xy(1, 0))
    p:cubicTo(Vector.xy(1, k), Vector.xy(k, 1), Vector.xy(0, 1))
    p:cubicTo(Vector.xy(-k, 1), Vector.xy(-1, k), Vector.xy(-1, 0))
    p:cubicTo(Vector.xy(-1, -k), Vector.xy(-k, -1), Vector.xy(0, -1))
    p:cubicTo(Vector.xy(k, -1), Vector.xy(1, -k), Vector.xy(1, 0))
    p:close()
    return p
end

local function buildGalaxyStar(): Path
    local p = Path.new()
    local c = 0.14
    p:moveTo(Vector.xy(0, -1))
    p:cubicTo(Vector.xy(c * 0.5, -c * 1.45), Vector.xy(c * 1.45, -c * 0.5), Vector.xy(1, 0))
    p:cubicTo(Vector.xy(c * 1.45, c * 0.5), Vector.xy(c * 0.5, c * 1.45), Vector.xy(0, 1))
    p:cubicTo(Vector.xy(-c * 0.5, c * 1.45), Vector.xy(-c * 1.45, c * 0.5), Vector.xy(-1, 0))
    p:cubicTo(Vector.xy(-c * 1.45, -c * 0.5), Vector.xy(-c * 0.5, -c * 1.45), Vector.xy(0, -1))
    p:close()
    return p
end

local function makeCirclePath(cx: number, cy: number, radius: number): Path
    local p = Path.new()
    local k = radius * 0.5522847498
    p:moveTo(Vector.xy(cx + radius, cy))
    p:cubicTo(Vector.xy(cx + radius, cy + k), Vector.xy(cx + k, cy + radius), Vector.xy(cx, cy + radius))
    p:cubicTo(Vector.xy(cx - k, cy + radius), Vector.xy(cx - radius, cy + k), Vector.xy(cx - radius, cy))
    p:cubicTo(Vector.xy(cx - radius, cy - k), Vector.xy(cx - k, cy - radius), Vector.xy(cx, cy - radius))
    p:cubicTo(Vector.xy(cx + k, cy - radius), Vector.xy(cx + radius, cy - k), Vector.xy(cx + radius, cy))
    p:close()
    return p
end

local function makeRectPath(x: number, y: number, w: number, h: number): Path
    local p = Path.new()
    p:moveTo(Vector.xy(x, y))
    p:lineTo(Vector.xy(x + w, y))
    p:lineTo(Vector.xy(x + w, y + h))
    p:lineTo(Vector.xy(x, y + h))
    p:close()
    return p
end

local function makeRoundedRect(x: number, y: number, w: number, h: number, r: number): Path
    local p = Path.new()
    local rad = math.min(r, w / 2, h / 2)
    local k = rad * 0.5522847498
    p:moveTo(Vector.xy(x + rad, y))
    p:lineTo(Vector.xy(x + w - rad, y))
    p:cubicTo(Vector.xy(x + w - rad + k, y), Vector.xy(x + w, y + rad - k), Vector.xy(x + w, y + rad))
    p:lineTo(Vector.xy(x + w, y + h - rad))
    p:cubicTo(Vector.xy(x + w, y + h - rad + k), Vector.xy(x + w - rad + k, y + h), Vector.xy(x + w - rad, y + h))
    p:lineTo(Vector.xy(x + rad, y + h))
    p:cubicTo(Vector.xy(x + rad - k, y + h), Vector.xy(x, y + h - rad + k), Vector.xy(x, y + h - rad))
    p:lineTo(Vector.xy(x, y + rad))
    p:cubicTo(Vector.xy(x, y + rad - k), Vector.xy(x + rad - k, y), Vector.xy(x + rad, y))
    p:close()
    return p
end

local function makeArcPath(cx: number, cy: number, radius: number, startAngle: number, sweepAngle: number, segments: number): Path
    local p = Path.new()
    if sweepAngle <= 0.001 then
        return p
    end
    for i = 0, segments do
        local a = startAngle + sweepAngle * (i / segments)
        local pt = Vector.xy(cx + math.cos(a) * radius, cy + math.sin(a) * radius)
        if i == 0 then
            p:moveTo(pt)
        else
            p:lineTo(pt)
        end
    end
    return p
end

local function makeEllipticalRing(cx: number, cy: number, rx: number, ry: number, tilt: number): Path
    local p = Path.new()
    local cosT = math.cos(tilt)
    local sinT = math.sin(tilt)
    local steps = 72
    for i = 0, steps do
        local a = (i / steps) * math.pi * 2
        local lx = math.cos(a) * rx
        local ly = math.sin(a) * ry
        local wx = cx + lx * cosT - ly * sinT
        local wy = cy + lx * sinT + ly * cosT
        if i == 0 then
            p:moveTo(Vector.xy(wx, wy))
        else
            p:lineTo(Vector.xy(wx, wy))
        end
    end
    p:close()
    return p
end

local function pointOnEllipse(cx: number, cy: number, rx: number, ry: number, tilt: number, angle: number): (number, number)
    local lx = math.cos(angle) * rx
    local ly = math.sin(angle) * ry
    local cosT = math.cos(tilt)
    local sinT = math.sin(tilt)
    return cx + lx * cosT - ly * sinT, cy + lx * sinT + ly * cosT
end

local function makeShapedText(font: Font, str: string, size: number, paint: Paint): Text
    local t = Text.new()
    t:append(str, {
        font = font,
        size = size,
        paint = paint,
    })
    return t
end

local function drawCenteredText(renderer: Renderer, text: Text?, centerX: number, centerY: number)
    if text == nil then
        return
    end
    local minB, maxB = text:bounds()
    local w = maxB.x - minB.x
    local h = maxB.y - minB.y
    local tx = centerX - (minB.x + w / 2)
    local ty = centerY - (minB.y + h / 2)
    renderer:save()
    renderer:transform(Mat2D.withTranslation(tx, ty))
    text:draw(renderer)
    renderer:restore()
end

local function drawLeftAlignedText(renderer: Renderer, text: Text?, leftX: number, centerY: number)
    if text == nil then
        return
    end
    local minB, maxB = text:bounds()
    local h = maxB.y - minB.y
    local tx = leftX - minB.x
    local ty = centerY - (minB.y + h / 2)
    renderer:save()
    renderer:transform(Mat2D.withTranslation(tx, ty))
    text:draw(renderer)
    renderer:restore()
end

local function drawRadialGlow(
    renderer: Renderer,
    paint: Paint,
    cx: number,
    cy: number,
    radius: number,
    r: number,
    g: number,
    b: number,
    peakAlpha: number
)
    if peakAlpha <= 1 or radius <= 1 then
        return
    end
    paint.gradient = Gradient.radial(Vector.xy(cx, cy), radius, {
        { position = 0.0, color = Color.rgba(r, g, b, math.floor(peakAlpha)) },
        { position = 0.38, color = Color.rgba(r, g, b, math.floor(peakAlpha * 0.42)) },
        { position = 0.74, color = Color.rgba(r, g, b, math.floor(peakAlpha * 0.10)) },
        { position = 1.0, color = Color.rgba(r, g, b, 0) },
    })
    renderer:drawPath(makeCirclePath(cx, cy, radius), paint)
end

local function spawnRing(self: App, maxR: number, duration: number, r: number, g: number, b: number, thickness: number)
    self.rings[#self.rings + 1] = {
        radius = 24,
        maxRadius = maxR,
        life = duration,
        maxLife = duration,
        r = r,
        g = g,
        b = b,
        thickness = thickness,
    }
end

local function spawnBurst(self: App, cx: number, cy: number, count: number, power: number, grandPrize: boolean)
    local palette = if grandPrize
        then {
            { r = 255, g = 224, b = 136 }, -- Champagne Gold
            { r = 255, g = 248, b = 220 }, -- Incandescent Starlight
            { r = 255, g = 86,  b = 134 }, -- Christmas Ruby Rose
            { r = 136, g = 104, b = 255 }, -- Galaxy Violet
            { r = 74,  g = 212, b = 255 }, -- Ice Cyan
        }
        else {
            { r = 132, g = 112, b = 255 },
            { r = 82,  g = 194, b = 255 },
            { r = 255, g = 224, b = 152 },
        }

    for _ = 1, count do
        if #self.particles >= MAX_PARTICLES then
            break
        end
        local angle = rand(self) * math.pi * 2
        local spd = power * (0.24 + rand(self) * 0.95)
        local c = palette[1 + math.floor(rand(self) * #palette)]
        local maxLife = if grandPrize then 1.0 + rand(self) * 1.25 else 0.6 + rand(self) * 0.6
        self.particles[#self.particles + 1] = {
            x = cx + (rand(self) - 0.5) * 16,
            y = cy + (rand(self) - 0.5) * 16,
            vx = math.cos(angle) * spd,
            vy = math.sin(angle) * spd - (if grandPrize then 78 else 22),
            size = if grandPrize then (4.0 + rand(self) * 8.5) else (2.4 + rand(self) * 4.5),
            life = maxLife,
            maxLife = maxLife,
            r = c.r,
            g = c.g,
            b = c.b,
            isStar = grandPrize and rand(self) < 0.48,
            rot = rand(self) * math.pi * 2,
            spin = (rand(self) - 0.5) * 6.5,
        }
    end
end

local function initBokeh(self: App)
    self.bokeh = {}
    local w = math.max(400, self.size.x)
    local h = math.max(400, self.size.y)
    for i = 1, BOKEH_COUNT do
        local isBg = i <= 20
        local tRoll = rand(self)
        local tint = if tRoll < 0.48 then 1 elseif tRoll < 0.84 then 2 else 3
        self.bokeh[#self.bokeh + 1] = {
            x = rand(self) * w,
            y = rand(self) * h,
            vx = (rand(self) - 0.5) * (if isBg then 9 else 18),
            vy = if isBg then (8 + rand(self) * 14) else (18 + rand(self) * 28),
            size = if isBg then (12 + rand(self) * 22) else (1.6 + rand(self) * 2.8),
            phase = rand(self) * math.pi * 2,
            layer = if isBg then 1 else 2,
            tint = tint,
        }
    end
end

local function updateClockText(self: App, str: string, r: number, g: number, b: number, a: number, glowR: number, glowG: number, glowB: number, glowA: number)
    local font = self.outfitBold or self.cjkExtraBold
    if font == nil then
        return
    end
    self.lastClockStr = str
    local mainPaint = Paint.with({ color = Color.rgba(r, g, b, a) })
    self.clockText = makeShapedText(font, str, self.clockSizePx, mainPaint)
    if glowA > 4 then
        local glowPaint = Paint.with({
            color = Color.rgba(glowR, glowG, glowB, glowA),
            feather = 14,
            blendMode = 'additive',
        })
        self.clockGlowText = makeShapedText(font, str, self.clockSizePx, glowPaint)
    else
        self.clockGlowText = nil
    end
end

local function rebuildStaticTexts(self: App)
    local cjkXB = self.cjkExtraBold or self.outfitBold
    local cjkB = self.cjkBold or cjkXB
    local cjkM = self.cjkMedium or cjkB
    if cjkXB == nil or cjkB == nil or cjkM == nil then
        return
    end

    local minDim = math.min(self.size.x, self.size.y)
    local isPortrait = self.size.y > self.size.x
    local scale = math.clamp(minDim / 720, 0.52, 1.32)
    local textScale = if isPortrait then math.clamp(self.size.x / 430, 0.78, 1.15) else scale
    self.clockSizePx = math.floor(if isPortrait then (66 * textScale) else (86 * scale))

    local target = targetSecondsOf(self)
    local nearTol = nearToleranceOf(self)

    self.headerTitleText = makeShapedText(
        cjkXB,
        'Galaxy 聖誕盲測挑戰',
        math.floor(if isPortrait then (26 * textScale) else (38 * scale)),
        Paint.with({ color = Color.rgba(252, 250, 255, 255) })
    )
    self.storeNoteText = makeShapedText(
        cjkM,
        '三星旗艦體驗館－微風南山',
        math.floor(if isPortrait then (11.5 * textScale) else (13 * scale)),
        Paint.with({ color = Color.rgba(210, 220, 245, 175) })
    )
    self.qrCaptionText = makeShapedText(
        cjkB,
        'LINE@ 兌換',
        math.floor(if isPortrait then (10.5 * textScale) else (12 * scale)),
        Paint.with({ color = Color.rgba(24, 24, 42, 235) })
    )

    if self.phase == 'idle' then
        self.ctaButtonText = makeShapedText(
            cjkXB,
            '點擊開始',
            math.floor(if isPortrait then (19 * textScale) else (21 * scale)),
            Paint.with({ color = Color.rgba(16, 11, 26, 255) })
        )
    elseif self.phase == 'charging' then
        self.ctaButtonText = makeShapedText(
            cjkB,
            '充能中…',
            math.floor(if isPortrait then (18 * textScale) else (19.5 * scale)),
            Paint.with({ color = Color.rgba(232, 240, 255, 220) })
        )
    elseif self.phase == 'stealth' then
        self.ctaButtonText = makeShapedText(
            cjkXB,
            string.format('鎖定 %.2f 秒', target),
            math.floor(if isPortrait then (20 * textScale) else (22 * scale)),
            Paint.with({ color = Color.rgba(255, 250, 246, 255) })
        )
    elseif self.phase == 'result' then
        local signStr = if self.deltaTime >= 0 then '+' else '-'
        local absErr = math.abs(self.deltaTime)
        local badgeSz = math.floor(if isPortrait then (12.5 * textScale) else (15 * scale))
        local prizeSz = math.floor(if isPortrait then (22 * textScale) else (30 * scale))
        local deltaSz = math.floor(if isPortrait then (13.5 * textScale) else (16 * scale))
        local subSz   = math.floor(if isPortrait then (11.5 * textScale) else (14 * scale))

        if self.prizeTier == 1 then
            self.resultBadgeText = makeShapedText(
                cjkB,
                '12.25 奇蹟命中 · 限量大獎',
                badgeSz,
                Paint.with({ color = Color.rgba(255, 224, 134, 255) })
            )
            self.resultPrizeTitleText = makeShapedText(
                cjkXB,
                '20吋摺疊行李箱',
                prizeSz,
                Paint.with({ color = Color.rgba(255, 246, 214, 255) })
            )
            self.resultDeltaText = makeShapedText(
                cjkB,
                '完美零誤差 0.00 秒！',
                deltaSz,
                Paint.with({ color = Color.rgba(116, 250, 214, 255) })
            )
            self.resultPrizeSubText = makeShapedText(
                cjkM,
                '加 LINE@ 現場核銷（送完為止）',
                subSz,
                Paint.with({ color = Color.rgba(238, 230, 255, 232) })
            )
        elseif self.prizeTier == 2 then
            self.resultBadgeText = makeShapedText(
                cjkB,
                string.format('誤差 ±%.2f 秒內 · 超神手感', nearTol),
                badgeSz,
                Paint.with({ color = Color.rgba(116, 236, 255, 255) })
            )
            self.resultPrizeTitleText = makeShapedText(
                cjkXB,
                '質感筋膜槍',
                prizeSz,
                Paint.with({ color = Color.rgba(246, 252, 255, 255) })
            )
            self.resultDeltaText = makeShapedText(
                cjkB,
                string.format('誤差 %s%.2f 秒', signStr, absErr),
                deltaSz,
                Paint.with({ color = Color.rgba(255, 222, 148, 250) })
            )
            self.resultPrizeSubText = makeShapedText(
                cjkM,
                '加 LINE@ 現場核銷（送完為止）',
                subSz,
                Paint.with({ color = Color.rgba(212, 228, 255, 232) })
            )
        else
            self.resultBadgeText = makeShapedText(
                cjkB,
                '挑戰完成 · 參加好禮',
                badgeSz,
                Paint.with({ color = Color.rgba(166, 198, 255, 245) })
            )
            self.resultPrizeTitleText = makeShapedText(
                cjkXB,
                '精美體驗好禮',
                prizeSz,
                Paint.with({ color = Color.rgba(252, 250, 255, 255) })
            )
            self.resultDeltaText = makeShapedText(
                cjkB,
                string.format('誤差 %s%.2f 秒', signStr, absErr),
                deltaSz,
                Paint.with({ color = Color.rgba(255, 218, 152, 245) })
            )
            self.resultPrizeSubText = makeShapedText(
                cjkM,
                '加 LINE@ 即可兌換（送完為止）',
                subSz,
                Paint.with({ color = Color.rgba(206, 222, 252, 232) })
            )
        end
        self.ctaButtonText = makeShapedText(
            cjkXB,
            '再玩一次',
            math.floor(if isPortrait then (19 * textScale) else (20 * scale)),
            Paint.with({ color = Color.rgba(16, 11, 26, 255) })
        )
    end

    self.textDirty = false
end

local function triggerResult(self: App, stoppedAt: number)
    local target = targetSecondsOf(self)
    local nearTol = nearToleranceOf(self)
    -- Snap to displayed hundredths so displaying "12.25" ALWAYS awards exact grand prize!
    local displayedHundredths = math.round(stoppedAt * 100)
    local targetHundredths = math.round(target * 100)
    self.stoppedTime = displayedHundredths / 100
    self.deltaTime = (displayedHundredths - targetHundredths) / 100
    local absDelta = math.abs(self.deltaTime)

    if displayedHundredths == targetHundredths then
        self.prizeTier = 1
        self.isGrandPrize = true
    elseif absDelta <= nearTol + 0.0001 then
        self.prizeTier = 2
        self.isGrandPrize = false
    else
        self.prizeTier = 3
        self.isGrandPrize = false
    end

    self.phase = 'result'
    self.resultAnimTime = 0
    self.burstWave = 1
    self.stealthFade = 1
    self.textDirty = true

    local cx = self.size.x / 2
    local cy = self.size.y * (if self.size.y > self.size.x then 0.33 else 0.35)
    local maxDiag = math.sqrt(self.size.x * self.size.x + self.size.y * self.size.y) * 0.65

    if self.prizeTier == 1 then
        emitSound(self, 5)
        self.flashAlpha = 0.85
        self.shakeTime = 0.44
        self.shakeMag = 11
        spawnRing(self, maxDiag, 1.0, 255, 224, 134, 7)
        spawnRing(self, maxDiag * 0.78, 0.80, 252, 82, 134, 5)
        spawnRing(self, maxDiag * 0.58, 0.62, 128, 110, 255, 4)
        spawnBurst(self, cx, cy, 150, 560, true)
    elseif self.prizeTier == 2 then
        emitSound(self, 7)
        self.flashAlpha = 0.45
        self.shakeTime = 0.24
        self.shakeMag = 6.5
        spawnRing(self, maxDiag * 0.65, 0.82, 92, 232, 255, 5)
        spawnRing(self, maxDiag * 0.45, 0.62, 255, 220, 138, 3.5)
        spawnBurst(self, cx, cy, 92, 410, true)
    else
        emitSound(self, 6)
        self.flashAlpha = 0.22
        self.shakeTime = 0.12
        self.shakeMag = 3.5
        spawnRing(self, maxDiag * 0.42, 0.65, 112, 184, 255, 3.5)
        spawnBurst(self, cx, cy, 42, 250, false)
    end
end

local function startChallenge(self: App)
    self.phase = 'charging'
    self.runTime = 0
    self.lastTickSec = 0
    self.stoppedTime = 0
    self.deltaTime = 0
    self.isGrandPrize = false
    self.stealthFade = 1
    self.flashAlpha = 0.18
    self.particles = {}
    self.rings = {}
    self.textDirty = true
    emitSound(self, 1)

    local cx = self.size.x / 2
    local cy = self.size.y * (if self.size.y > self.size.x then 0.44 else 0.48)
    spawnRing(self, math.min(self.size.x, self.size.y) * 0.44, 0.56, 108, 172, 255, 3.5)
    spawnBurst(self, cx, cy, 26, 200, false)
end

function init(self: App, context: Context): boolean
    local rawOutfit = context:font('Outfit')
    local rawCjk = context:font('NotoSansTC')

    if rawOutfit ~= nil then
        self.outfitBold = rawOutfit:withOptions({ wght = 800 }, { tnum = 1 })
    end
    if rawCjk ~= nil then
        self.cjkExtraBold = rawCjk:withOptions({ wght = 800 })
        self.cjkBold = rawCjk:withOptions({ wght = 700 })
        self.cjkMedium = rawCjk:withOptions({ wght = 500 })
    end

    self.qrImage = context:image('LineQR')
    self.qrSampler = ImageSampler('clamp', 'clamp', 'nearest')

    self.unitCircle = buildUnitCircle()
    self.starPath = buildGalaxyStar()
    self.fillPaint = Paint.new()
    self.addFillPaint = Paint.with({ blendMode = 'additive' })
    self.strokePaint = Paint.with({ style = 'stroke', cap = 'round', join = 'round', thickness = 2, color = Color.rgb(255, 255, 255) })
    self.glowStrokePaint = Paint.with({ style = 'stroke', cap = 'round', join = 'round', thickness = 6, feather = 10, blendMode = 'additive', color = Color.rgb(255, 255, 255) })

    initBokeh(self)
    rebuildStaticTexts(self)
    updateClockText(self, string.format('%05.2f', targetSecondsOf(self)), 255, 244, 214, 255, 255, 198, 96, 130)
    return true
end

function resize(self: App, size: Vector)
    self.size = size
    rebuildStaticTexts(self)
    if self.phase == 'idle' then
        updateClockText(self, string.format('%05.2f', targetSecondsOf(self)), 255, 244, 214, 255, 255, 198, 96, 130)
    end
end

function update(self: App)
    self.textDirty = true
end

function advance(self: App, seconds: number): boolean
    local dt = math.min(seconds, 0.05)
    self.elapsedTotal += dt

    if self.size.x < 10 or self.size.y < 10 then
        return true
    end

    local layoutKey = math.floor(self.size.x) * 4096 + math.floor(self.size.y)
    if self.lastLayoutKey ~= layoutKey then
        self.lastLayoutKey = layoutKey
        initBokeh(self)
        self.textDirty = true
    end

    if self.flashAlpha > 0 then
        self.flashAlpha = math.max(0, self.flashAlpha - dt * 2.2)
    end

    local hideAt = hideAtSecondsOf(self)
    local target = targetSecondsOf(self)

    for _, fl in self.bokeh do
        fl.y += fl.vy * dt
        fl.x += (fl.vx + math.sin(self.elapsedTotal * 0.55 + fl.phase) * (if fl.layer == 1 then 8 else 14)) * dt
        if fl.y > self.size.y + fl.size + 12 then
            fl.y = -fl.size - 12
            fl.x = rand(self) * self.size.x
        end
        if fl.x < -fl.size - 12 then
            fl.x = self.size.x + fl.size + 12
        elseif fl.x > self.size.x + fl.size + 12 then
            fl.x = -fl.size - 12
        end
    end

    if self.phase == 'charging' then
        self.runTime += dt
        self.orbChargePulse = math.min(1, self.runTime / math.max(0.5, hideAt))

        -- Emit crisp chronograph crystal ticks at 1.00s and 2.00s during visible charge
        local wholeSec = math.floor(self.runTime)
        if wholeSec > self.lastTickSec and wholeSec < hideAt then
            self.lastTickSec = wholeSec
            emitSound(self, 2)
        end

        if rand(self) < 0.6 and #self.particles < MAX_PARTICLES then
            local cx = self.size.x / 2
            local cy = self.size.y * (if self.size.y > self.size.x then 0.44 else 0.48)
            local dist = math.min(self.size.x, self.size.y) * (0.24 + rand(self) * 0.14)
            local ang = rand(self) * math.pi * 2
            local spd = 140 + 180 * self.orbChargePulse
            self.particles[#self.particles + 1] = {
                x = cx + math.cos(ang) * dist,
                y = cy + math.sin(ang) * dist,
                vx = -math.cos(ang) * spd,
                vy = -math.sin(ang) * spd,
                size = 2.2 + rand(self) * 2.8,
                life = 0.46,
                maxLife = 0.46,
                r = if rand(self) < 0.55 then 255 else 102,
                g = if rand(self) < 0.55 then 216 else 188,
                b = if rand(self) < 0.55 then 128 else 255,
                isStar = rand(self) < 0.25,
                rot = rand(self) * 6,
                spin = 3,
            }
        end

        if self.runTime >= hideAt then
            self.phase = 'stealth'
            self.flashAlpha = 0.32
            self.textDirty = true
            emitSound(self, 3)
            local maxR = math.min(self.size.x, self.size.y) * 0.58
            spawnRing(self, maxR, 0.78, 148, 114, 255, 4.5)
            spawnRing(self, maxR * 0.75, 0.60, 255, 214, 132, 3.0)
        end
    elseif self.phase == 'stealth' then
        self.runTime += dt
        self.stealthFade = math.max(0, self.stealthFade - dt * 2.2)
        if self.runTime >= 30.0 then
            triggerResult(self, self.runTime)
        end
    elseif self.phase == 'result' then
        self.resultAnimTime += dt
        if self.isGrandPrize then
            if self.burstWave == 1 and self.resultAnimTime >= 0.22 then
                self.burstWave = 2
                spawnBurst(self, self.size.x * 0.24, self.size.y * 0.28, 72, 420, true)
                spawnBurst(self, self.size.x * 0.76, self.size.y * 0.28, 72, 420, true)
            elseif self.burstWave == 2 and self.resultAnimTime >= 0.56 then
                self.burstWave = 3
                spawnBurst(self, self.size.x * 0.50, self.size.y * 0.20, 86, 460, true)
            end
        end
    end

    if self.shakeTime > 0 then
        self.shakeTime = math.max(0, self.shakeTime - dt)
    end

    local ri = 1
    while ri <= #self.rings do
        local ring = self.rings[ri]
        ring.life -= dt
        if ring.life <= 0 then
            self.rings[ri] = self.rings[#self.rings]
            self.rings[#self.rings] = nil
        else
            local progress = 1 - (ring.life / ring.maxLife)
            local eased = 1 - (1 - progress) * (1 - progress) * (1 - progress)
            ring.radius = 24 + (ring.maxRadius - 24) * eased
            ri += 1
        end
    end

    local pi = 1
    while pi <= #self.particles do
        local p = self.particles[pi]
        p.x += p.vx * dt
        p.y += p.vy * dt
        if self.phase == 'result' then
            p.vy += (if self.isGrandPrize then 220 else 135) * dt
            p.vx *= 0.985
        end
        p.rot += p.spin * dt
        p.life -= dt
        if p.life <= 0 then
            self.particles[pi] = self.particles[#self.particles]
            self.particles[#self.particles] = nil
        else
            pi += 1
        end
    end

    if self.textDirty then
        rebuildStaticTexts(self)
    end

    if self.phase == 'idle' then
        updateClockText(self, string.format('%05.2f', target), 255, 246, 220, 255, 255, 198, 96, 130)
    elseif self.phase == 'charging' then
        local gR = math.floor(96 + 159 * self.orbChargePulse)
        local gG = math.floor(178 + 38 * self.orbChargePulse)
        local gB = math.floor(255 - 125 * self.orbChargePulse)
        updateClockText(self, string.format('%05.2f', self.runTime), 255, 255, 255, 255, gR, gG, gB, 165)
    elseif self.phase == 'stealth' then
        if self.stealthFade > 0.05 then
            local a = math.floor(250 * self.stealthFade)
            updateClockText(self, string.format('%05.2f', self.runTime), 210, 224, 255, a, 128, 114, 255, math.floor(120 * self.stealthFade))
        else
            updateClockText(self, '??.??', 168, 182, 232, 165, 112, 92, 235, 70)
        end
    elseif self.phase == 'result' then
        if self.isGrandPrize then
            updateClockText(self, string.format('%05.2f', self.stoppedTime), 255, 246, 206, 255, 255, 202, 86, 210)
        else
            updateClockText(self, string.format('%05.2f', self.stoppedTime), 248, 250, 255, 255, 96, 174, 255, 140)
        end
    end

    return true
end

function draw(self: App, renderer: Renderer)
    local w = self.size.x
    local h = self.size.y
    if w < 10 or h < 10 then
        return
    end

    local isPortrait = h > w
    local minDim = math.min(w, h)
    local scale = math.clamp(minDim / 720, 0.52, 1.32)
    local cx = w / 2

    -- Dedicated zero-overlap vertical bands for mobile portrait vs desktop landscape!
    local topTitleY = if isPortrait then math.max(58, h * 0.095) else (h * 0.092)
    local btnH = if isPortrait then math.clamp(h * 0.072, 48, 56) else (62 * scale)
    local btnW = if isPortrait then math.min(w - 28, 360) else math.min(w - 48 * scale, 400 * scale)
    local btnY = h - btnH - (if isPortrait then 16 else 30 * scale)
    -- On mobile portrait, stats strip ONLY appears in 'result' phase with generous breathing room!
    local statsReserveH = if isPortrait and self.phase == 'result' then 92 else 0
    local cardH = if isPortrait then math.clamp(h * 0.185, 118, 144) else (188 * scale)
    local cardY = btnY - statsReserveH - cardH - (if isPortrait then 14 else 20 * scale)

    local orbTopBound = topTitleY + (if isPortrait then 34 else 48 * scale)
    local orbBottomBound = if self.phase == 'result'
        then (cardY - (if isPortrait then 14 else 18 * scale))
        else (btnY - statsReserveH - (if isPortrait then 20 else 36 * scale))
    local availOrbH = math.max(110, orbBottomBound - orbTopBound)
    local orbY = (orbTopBound + orbBottomBound) / 2
    local maxOrbRByH = availOrbH * 0.34
    local maxOrbRByW = w * (if isPortrait then 0.27 else 0.215)
    local orbBaseR = math.min(maxOrbRByH, maxOrbRByW)

    renderer:save()
    if self.shakeTime > 0 then
        local ox = (rand(self) - 0.5) * 2 * self.shakeMag
        local oy = (rand(self) - 0.5) * 2 * self.shakeMag
        renderer:transform(Mat2D.withTranslation(ox, oy))
    end

    -- 1. Luxury Velvet Cosmos Vertical Gradient Backdrop
    local bgPaint = Paint.with({
        gradient = Gradient.linear(Vector.xy(0, 0), Vector.xy(0, h), {
            { position = 0.0, color = Color.rgb(5, 6, 18) },
            { position = 0.48, color = Color.rgb(10, 12, 34) },
            { position = 1.0, color = Color.rgb(4, 5, 14) },
        }),
    })
    renderer:drawPath(makeRectPath(0, 0, w, h), bgPaint)

    -- 2. Smooth Radial Aurora Nebulae
    local drift1 = math.sin(self.elapsedTotal * 0.35) * 32 * scale
    local drift2 = math.cos(self.elapsedTotal * 0.28) * 28 * scale
    drawRadialGlow(renderer, self.addFillPaint, w * 0.20 + drift1, h * 0.22, minDim * 0.72, 108, 66, 255, 72)
    drawRadialGlow(renderer, self.addFillPaint, w * 0.82 - drift2, h * 0.78, minDim * 0.75, 32, 126, 255, 62)
    drawRadialGlow(
        renderer,
        self.addFillPaint,
        w * 0.78 + drift2 * 0.6,
        h * 0.20,
        minDim * 0.56,
        236, 62, 114,
        if self.isGrandPrize and self.phase == 'result' then 82 else 36
    )

    -- 3. Background DSLR Bokeh Snow Lights
    for _, fl in self.bokeh do
        if fl.layer == 1 then
            local twinkle = 0.5 + 0.5 * math.sin(self.elapsedTotal * 1.4 + fl.phase)
            local r, g, b = 255, 214, 134
            if fl.tint == 2 then
                r, g, b = 128, 198, 255
            elseif fl.tint == 3 then
                r, g, b = 248, 92, 142
            end
            drawRadialGlow(renderer, self.addFillPaint, fl.x, fl.y, fl.size * scale, r, g, b, 34 * twinkle)
        end
    end

    -- 4. 3D Volumetric Galaxy Energy Orb
    local visibility = if self.phase == 'stealth' then self.stealthFade else 1.0
    local chargeBoost = if self.phase == 'charging' then self.orbChargePulse else (if self.phase == 'result' and self.isGrandPrize then 1.25 else 0.45)
    local breathe = if self.phase == 'stealth' then 0 else math.sin(self.elapsedTotal * (2.0 + chargeBoost * 3.2)) * 0.025
    local orbR = orbBaseR * (1 + breathe + (if self.phase == 'charging' then chargeBoost * 0.08 else 0))

    if visibility > 0.02 then
        local auraR = orbR * (2.25 + chargeBoost * 0.35)
        if self.phase == 'result' and self.isGrandPrize then
            drawRadialGlow(renderer, self.addFillPaint, cx, orbY, auraR, 255, 206, 98, 165 * visibility)
            drawRadialGlow(renderer, self.addFillPaint, cx, orbY, auraR * 0.72, 248, 74, 132, 95 * visibility)
        else
            local br = math.floor(68 + 160 * chargeBoost)
            local bg = math.floor(118 + 76 * chargeBoost)
            local bb = math.floor(255 - 80 * chargeBoost)
            drawRadialGlow(renderer, self.addFillPaint, cx, orbY, auraR, br, bg, bb, (98 + chargeBoost * 65) * visibility)
            drawRadialGlow(renderer, self.addFillPaint, cx, orbY, orbR * 1.48, 128, 78, 255, (72 + chargeBoost * 45) * visibility)
        end
    end

    -- Precision 60-Tick Chronograph Dial Ring
    local tickOuterR = orbBaseR + 22 * scale
    local tickCount = 60
    local activeTicks = if self.phase == 'charging'
        then math.floor(math.clamp(self.runTime / math.max(0.5, hideAtSecondsOf(self)), 0, 1) * tickCount)
        elseif self.phase == 'result' and self.isGrandPrize then tickCount
        else 0
    local tickVis = if self.phase == 'stealth' then math.max(0.18, self.stealthFade) else 1.0

    for i = 0, tickCount - 1 do
        local ang = -math.pi / 2 + (i / tickCount) * math.pi * 2
        local isMajor = (i % 5 == 0)
        local len = (if isMajor then 9.5 else 4.8) * scale
        local r1 = tickOuterR - len
        local r2 = tickOuterR
        local tickPath = Path.new()
        tickPath:moveTo(Vector.xy(cx + math.cos(ang) * r1, orbY + math.sin(ang) * r1))
        tickPath:lineTo(Vector.xy(cx + math.cos(ang) * r2, orbY + math.sin(ang) * r2))

        local isLit = i < activeTicks
        if isLit then
            self.strokePaint.thickness = (if isMajor then 2.5 else 1.5) * scale
            self.strokePaint.color = Color.rgba(255, 224, 138, math.floor(245 * tickVis))
        else
            self.strokePaint.thickness = (if isMajor then 1.7 else 1.0) * scale
            self.strokePaint.color = Color.rgba(162, 186, 245, math.floor((if isMajor then 115 else 48) * tickVis))
        end
        renderer:drawPath(tickPath, self.strokePaint)
    end

    -- Clipped 3D Crystal-Glass Sphere Interior
    local orbPath = makeCirclePath(cx, orbY, orbR)
    if visibility > 0.02 then
        renderer:save()
        renderer:modulateOpacity(visibility)

        local spherePaint = Paint.with({
            gradient = Gradient.radial(Vector.xy(cx - orbR * 0.28, orbY - orbR * 0.30), orbR * 1.45, {
                { position = 0.0, color = Color.rgb(34, 46, 108) },
                { position = 0.42, color = Color.rgb(14, 18, 52) },
                { position = 0.82, color = Color.rgb(7, 8, 24) },
                { position = 1.0, color = Color.rgb(24, 34, 86) },
            }),
        })
        renderer:drawPath(orbPath, spherePaint)

        renderer:save()
        renderer:clipPath(orbPath)

        local swirl1X = cx + math.cos(self.elapsedTotal * (0.9 + chargeBoost * 1.6)) * orbR * 0.42
        local swirl1Y = orbY + math.sin(self.elapsedTotal * (0.7 + chargeBoost * 1.4)) * orbR * 0.36
        drawRadialGlow(renderer, self.addFillPaint, swirl1X, swirl1Y, orbR * 0.92, 122, 82, 255, 135)

        local swirl2X = cx + math.cos(-self.elapsedTotal * (0.8 + chargeBoost * 1.5) + 2.1) * orbR * 0.45
        local swirl2Y = orbY + math.sin(-self.elapsedTotal * (1.0 + chargeBoost * 1.3) + 1.2) * orbR * 0.38
        drawRadialGlow(renderer, self.addFillPaint, swirl2X, swirl2Y, orbR * 0.86, 46, 186, 255, 118)

        local swirl3X = cx + math.cos(self.elapsedTotal * 0.65 + 4.2) * orbR * 0.35
        local swirl3Y = orbY + math.sin(self.elapsedTotal * 0.85 + 3.8) * orbR * 0.35
        drawRadialGlow(renderer, self.addFillPaint, swirl3X, swirl3Y, orbR * 0.78, 255, 206, 112, 75 + chargeBoost * 70)

        -- Sculpted Four-Pointed Galaxy Star inside the Glass Core
        local starScale = orbR * (0.62 + chargeBoost * 0.14)
        local starRot = self.elapsedTotal * (0.28 + chargeBoost * 1.4)
        local cs = math.cos(starRot) * starScale
        local sn = math.sin(starRot) * starScale

        local starBloomPaint = Paint.with({
            color = Color.rgba(255, 218, 136, math.floor(78 + chargeBoost * 62)),
            feather = 16,
            blendMode = 'additive',
        })
        renderer:save()
        renderer:transform(Mat2D.values(cs * 1.08, sn * 1.08, -sn * 1.08, cs * 1.08, cx, orbY))
        renderer:drawPath(self.starPath, starBloomPaint)
        renderer:restore()

        local starCorePaint = Paint.with({
            color = Color.rgba(255, 240, 198, math.floor(54 + chargeBoost * 42)),
            blendMode = 'additive',
        })
        renderer:save()
        renderer:transform(Mat2D.values(cs, sn, -sn, cs, cx, orbY))
        renderer:drawPath(self.starPath, starCorePaint)
        renderer:restore()

        -- 3D Crystal Specular Highlights
        drawRadialGlow(renderer, self.addFillPaint, cx - orbR * 0.42, orbY - orbR * 0.48, orbR * 0.56, 214, 232, 255, 76)
        drawRadialGlow(renderer, self.addFillPaint, cx + orbR * 0.44, orbY + orbR * 0.52, orbR * 0.46, 255, 206, 126, 64)

        renderer:restore() -- end clipPath

        -- Dual Tilted Feathered Plasma Orbital Rings + Orbiting Comet Pearls
        local tilt1 = 0.36 + self.elapsedTotal * (0.35 + chargeBoost * 1.6)
        local tilt2 = -0.48 - self.elapsedTotal * (0.28 + chargeBoost * 1.2)
        local ring1 = makeEllipticalRing(cx, orbY, orbR * 1.32, orbR * 0.42, tilt1)
        local ring2 = makeEllipticalRing(cx, orbY, orbR * 1.22, orbR * 0.48, tilt2)

        self.glowStrokePaint.thickness = 6.5 * scale
        self.glowStrokePaint.feather = 9 * scale
        self.glowStrokePaint.color = Color.rgba(96, 174, 255, 145)
        renderer:drawPath(ring1, self.glowStrokePaint)

        self.strokePaint.thickness = 2.0 * scale
        self.strokePaint.gradient = Gradient.linear(Vector.xy(cx - orbR, orbY - orbR * 0.5), Vector.xy(cx + orbR, orbY + orbR * 0.5), {
            { position = 0.0, color = Color.rgba(128, 224, 255, 235) },
            { position = 0.5, color = Color.rgba(156, 120, 255, 195) },
            { position = 1.0, color = Color.rgba(255, 224, 152, 225) },
        })
        renderer:drawPath(ring1, self.strokePaint)

        self.glowStrokePaint.thickness = 5.5 * scale
        self.glowStrokePaint.feather = 8 * scale
        self.glowStrokePaint.color = Color.rgba(255, 198, 114, 130)
        renderer:drawPath(ring2, self.glowStrokePaint)

        self.strokePaint.thickness = 1.8 * scale
        self.strokePaint.gradient = Gradient.linear(Vector.xy(cx + orbR, orbY - orbR * 0.5), Vector.xy(cx - orbR, orbY + orbR * 0.5), {
            { position = 0.0, color = Color.rgba(255, 238, 184, 245) },
            { position = 0.55, color = Color.rgba(255, 148, 168, 175) },
            { position = 1.0, color = Color.rgba(140, 178, 255, 210) },
        })
        renderer:drawPath(ring2, self.strokePaint)
        self.strokePaint.gradient = nil

        local p1x, p1y = pointOnEllipse(cx, orbY, orbR * 1.32, orbR * 0.42, tilt1, self.elapsedTotal * 2.1)
        drawRadialGlow(renderer, self.addFillPaint, p1x, p1y, 16 * scale, 136, 226, 255, 225)
        self.fillPaint.color = Color.rgb(255, 255, 255)
        renderer:drawPath(makeCirclePath(p1x, p1y, 3.2 * scale), self.fillPaint)

        local p2x, p2y = pointOnEllipse(cx, orbY, orbR * 1.22, orbR * 0.48, tilt2, -self.elapsedTotal * 1.7 + 2.4)
        drawRadialGlow(renderer, self.addFillPaint, p2x, p2y, 18 * scale, 255, 216, 126, 235)
        renderer:drawPath(makeCirclePath(p2x, p2y, 3.5 * scale), self.fillPaint)

        -- Metallic Gradient Rim Border around the Orb
        self.glowStrokePaint.thickness = 5.5 * scale
        self.glowStrokePaint.feather = 10 * scale
        self.glowStrokePaint.color = if self.phase == 'result' and self.isGrandPrize
            then Color.rgba(255, 214, 118, 185)
            else Color.rgba(104, 168, 255, 135)
        renderer:drawPath(orbPath, self.glowStrokePaint)

        self.strokePaint.thickness = 2.4 * scale
        self.strokePaint.gradient = Gradient.linear(Vector.xy(cx - orbR, orbY - orbR), Vector.xy(cx + orbR, orbY + orbR), {
            { position = 0.0, color = Color.rgba(214, 236, 255, 235) },
            { position = 0.5, color = Color.rgba(128, 124, 255, 195) },
            { position = 1.0, color = Color.rgba(255, 218, 134, 240) },
        })
        renderer:drawPath(orbPath, self.strokePaint)
        self.strokePaint.gradient = nil

        -- Feathered Glowing 3-Second Charge Progress Arc
        if self.phase == 'charging' then
            local hideAt = math.max(0.5, hideAtSecondsOf(self))
            local frac = math.clamp(self.runTime / hideAt, 0, 1)
            local arcR = orbR + 12 * scale
            local arc = makeArcPath(cx, orbY, arcR, -math.pi / 2, frac * math.pi * 2, 56)

            self.glowStrokePaint.thickness = 9 * scale
            self.glowStrokePaint.feather = 10 * scale
            self.glowStrokePaint.color = Color.rgba(255, 212, 116, 210)
            renderer:drawPath(arc, self.glowStrokePaint)

            self.strokePaint.thickness = 4.2 * scale
            self.strokePaint.color = Color.rgba(255, 242, 200, 255)
            renderer:drawPath(arc, self.strokePaint)

            local tipAng = -math.pi / 2 + frac * math.pi * 2
            local tx = cx + math.cos(tipAng) * arcR
            local ty = orbY + math.sin(tipAng) * arcR
            drawRadialGlow(renderer, self.addFillPaint, tx, ty, 20 * scale, 255, 234, 168, 255)
        end

        renderer:restore()
    end

    -- 5. Stealth Blind Mode: Obsidian Eclipse Sphere
    if self.phase == 'stealth' then
        local stealthIn = 1 - self.stealthFade
        if stealthIn > 0.02 then
            renderer:save()
            renderer:modulateOpacity(stealthIn)

            local eclipsePath = makeCirclePath(cx, orbY, orbBaseR)
            self.glowStrokePaint.thickness = 10 * scale
            self.glowStrokePaint.feather = 16 * scale
            self.glowStrokePaint.color = Color.rgba(142, 116, 255, 95)
            renderer:drawPath(eclipsePath, self.glowStrokePaint)

            local darkOrbPaint = Paint.with({
                gradient = Gradient.radial(Vector.xy(cx - orbBaseR * 0.25, orbY - orbBaseR * 0.25), orbBaseR * 1.2, {
                    { position = 0.0, color = Color.rgba(18, 20, 44, 215) },
                    { position = 0.75, color = Color.rgba(7, 8, 20, 235) },
                    { position = 1.0, color = Color.rgba(24, 22, 54, 220) },
                }),
            })
            renderer:drawPath(eclipsePath, darkOrbPaint)

            self.strokePaint.thickness = 1.5 * scale
            self.strokePaint.gradient = Gradient.linear(Vector.xy(cx - orbBaseR, orbY - orbBaseR), Vector.xy(cx + orbBaseR, orbY + orbBaseR), {
                { position = 0.0, color = Color.rgba(255, 224, 152, 120) },
                { position = 0.5, color = Color.rgba(130, 146, 218, 65) },
                { position = 1.0, color = Color.rgba(255, 214, 138, 110) },
            })
            renderer:drawPath(eclipsePath, self.strokePaint)
            self.strokePaint.gradient = nil

            renderer:restore()
        end
    end

    -- 6. Feathered Expanding Shockwave Rings
    for _, ring in self.rings do
        local alpha = math.clamp(ring.life / ring.maxLife, 0, 1)
        local rp = makeCirclePath(cx, orbY, ring.radius)
        self.glowStrokePaint.thickness = ring.thickness * 2.2 * alpha * scale
        self.glowStrokePaint.feather = 12 * scale
        self.glowStrokePaint.color = Color.rgba(ring.r, ring.g, ring.b, math.floor(195 * alpha))
        renderer:drawPath(rp, self.glowStrokePaint)

        self.strokePaint.thickness = ring.thickness * alpha * scale
        self.strokePaint.color = Color.rgba(255, 250, 238, math.floor(235 * alpha))
        renderer:drawPath(rp, self.strokePaint)
    end

    -- 7. Dynamic Luminous Digital Clock (Outfit 800 Tabular Numerals + Additive Glow)
    local clockText = self.clockText
    if clockText ~= nil then
        if self.phase == 'result' and self.isGrandPrize then
            local minB, maxB = clockText:bounds()
            local cw = maxB.x - minB.x
            local ch = maxB.y - minB.y
            local baseX = cx - (minB.x + cw / 2)
            local baseY = orbY - (minB.y + ch / 2)
            local glyphGlow = Paint.with({ color = Color.rgba(255, 206, 98, 190), feather = 14, blendMode = 'additive' })
            local glyphCore = Paint.with({ color = Color.rgba(255, 248, 216, 255) })
            renderer:save()
            renderer:transform(Mat2D.withTranslation(baseX, baseY))
            for _, line in clockText:lines() do
                for idx, glyph in line do
                    local wave = math.sin(self.resultAnimTime * 6.5 - idx * 0.6) * 5.5 * scale
                    local gp = glyph.font:glyphPath(glyph.id)
                    renderer:save()
                    renderer:transform(Mat2D.withTranslation(0, wave) * glyph.transform)
                    renderer:drawPath(gp, glyphGlow)
                    renderer:drawPath(gp, glyphCore)
                    renderer:restore()
                end
            end
            renderer:restore()
        else
            drawCenteredText(renderer, self.clockGlowText, cx, orbY)
            drawCenteredText(renderer, clockText, cx, orbY)
        end
    end

    -- 8. Foreground Twinkling Snow & Celebratory Supernova Particles
    for _, fl in self.bokeh do
        if fl.layer == 2 then
            local twinkle = 0.4 + 0.6 * math.sin(self.elapsedTotal * 2.4 + fl.phase)
            self.fillPaint.color = if fl.tint == 1
                then Color.rgba(255, 226, 152, math.floor(175 * twinkle))
                else Color.rgba(220, 236, 255, math.floor(155 * twinkle))
            renderer:drawPath(makeCirclePath(fl.x, fl.y, fl.size * scale), self.fillPaint)
        end
    end

    for _, p in self.particles do
        local alpha = math.clamp(p.life / p.maxLife, 0, 1)
        local s = p.size * (0.35 + 0.65 * alpha) * scale
        if p.isStar then
            local c = math.cos(p.rot) * s * 1.55
            local sn = math.sin(p.rot) * s * 1.55
            local starBloom = Paint.with({ color = Color.rgba(p.r, p.g, p.b, math.floor(185 * alpha)), feather = 8, blendMode = 'additive' })
            renderer:save()
            renderer:transform(Mat2D.values(c, sn, -sn, c, p.x, p.y))
            renderer:drawPath(self.starPath, starBloom)
            self.fillPaint.color = Color.rgba(255, 252, 240, math.floor(245 * alpha))
            renderer:drawPath(self.starPath, self.fillPaint)
            renderer:restore()
        else
            drawRadialGlow(renderer, self.addFillPaint, p.x, p.y, s * 2.4, p.r, p.g, p.b, 215 * alpha)
            self.fillPaint.color = Color.rgba(255, 250, 242, math.floor(230 * alpha))
            renderer:drawPath(makeCirclePath(p.x, p.y, s * 0.55), self.fillPaint)
        end
    end

    if self.flashAlpha > 0.01 then
        local flashPaint = Paint.with({
            blendMode = 'additive',
            color = if self.isGrandPrize
                then Color.rgba(255, 224, 148, math.floor(210 * self.flashAlpha))
                else Color.rgba(128, 178, 255, math.floor(145 * self.flashAlpha)),
        })
        renderer:drawPath(makeRectPath(0, 0, w, h), flashPaint)
    end

    renderer:restore()

    -- 9. Clean Minimal Title Header + Top-Left Store Watermark (non-overlapping with top-right sound button)
    drawCenteredText(renderer, self.headerTitleText, cx, topTitleY)
    drawLeftAlignedText(renderer, self.storeNoteText, 16, if isPortrait then 22 else (22 * scale))

    if self.headerTitleText ~= nil then
        local minB, maxB = self.headerTitleText:bounds()
        local titleHalfW = (maxB.x - minB.x) / 2
        local sSpark = if isPortrait then 8 else (11 * scale)
        local sparkPaint = Paint.with({ color = Color.rgba(255, 224, 142, 245), blendMode = 'additive' })
        local sparkBloom = Paint.with({ color = Color.rgba(255, 206, 108, 155), feather = 6 * scale, blendMode = 'additive' })
        for _, side in { -1, 1 } do
            local sx = cx + side * (titleHalfW + (if isPortrait then 16 else 24 * scale))
            renderer:save()
            renderer:transform(Mat2D.values(sSpark, 0, 0, sSpark, sx, topTitleY))
            renderer:drawPath(self.starPath, sparkBloom)
            renderer:drawPath(self.starPath, sparkPaint)
            renderer:restore()
        end
    end

    -- 10. Side-by-Side Result Card (strictly above stats strip & CTA button!) + Primary CTA Button
    local btnX = cx - btnW / 2

    if self.phase == 'result' then
        local cardW = if isPortrait then math.min(w - 28, 440) else math.min(w - 36 * scale, 750 * scale)
        local cardX = cx - cardW / 2
        local cardPath = makeRoundedRect(cardX, cardY, cardW, cardH, if isPortrait then 18 else (24 * scale))

        -- Ambient bloom behind card
        local cardGlow = Paint.with({
            color = if self.isGrandPrize then Color.rgba(255, 198, 96, 56) else Color.rgba(86, 152, 255, 42),
            feather = 18 * scale,
            blendMode = 'additive',
        })
        renderer:drawPath(cardPath, cardGlow)

        local cardBg = Paint.with({
            gradient = Gradient.linear(Vector.xy(cardX, cardY), Vector.xy(cardX, cardY + cardH), {
                { position = 0.0, color = if self.isGrandPrize then Color.rgba(38, 22, 56, 238) else Color.rgba(18, 22, 50, 236) },
                { position = 1.0, color = Color.rgba(10, 11, 26, 245) },
            }),
        })
        renderer:drawPath(cardPath, cardBg)

        self.strokePaint.thickness = if self.isGrandPrize then 2.2 else 1.5
        self.strokePaint.gradient = Gradient.linear(Vector.xy(cardX, cardY), Vector.xy(cardX + cardW, cardY + cardH), {
            { position = 0.0, color = if self.isGrandPrize then Color.rgba(255, 236, 168, 245) else Color.rgba(148, 206, 255, 195) },
            { position = 0.5, color = if self.isGrandPrize then Color.rgba(248, 92, 146, 185) else Color.rgba(130, 110, 255, 145) },
            { position = 1.0, color = Color.rgba(255, 220, 142, 225) },
        })
        renderer:drawPath(cardPath, self.strokePaint)
        self.strokePaint.gradient = nil

        -- Right Side: High-Contrast Pure-White Rounded LINE@ QR Code Box
        local qrPadOuter = if isPortrait then 12 else (18 * scale)
        local qrBoxSize = cardH - qrPadOuter * 2
        local qrBoxX = cardX + cardW - qrBoxSize - qrPadOuter
        local qrBoxY = cardY + qrPadOuter
        local qrBoxPath = makeRoundedRect(qrBoxX, qrBoxY, qrBoxSize, qrBoxSize, if isPortrait then 12 else (16 * scale))
        self.fillPaint.color = Color.rgb(255, 255, 255)
        renderer:drawPath(qrBoxPath, self.fillPaint)

        local qrImg = self.qrImage
        local qrSamp = self.qrSampler
        if qrImg ~= nil and qrSamp ~= nil and qrImg.width > 0 then
            local qrPad = if isPortrait then 6 else (10 * scale)
            local captionSpace = if isPortrait then 15 else (18 * scale)
            local targetDrawSize = math.max(32, qrBoxSize - qrPad * 2 - captionSpace)
            local imgScale = targetDrawSize / math.max(qrImg.width, qrImg.height)
            local drawW = qrImg.width * imgScale
            local drawH = qrImg.height * imgScale
            local qx = qrBoxX + (qrBoxSize - drawW) / 2
            local qy = qrBoxY + qrPad * 0.75 + (targetDrawSize - drawH) / 2
            renderer:save()
            renderer:transform(Mat2D.values(imgScale, 0, 0, imgScale, qx, qy))
            renderer:drawImage(qrImg, qrSamp, 'srcOver', 1)
            renderer:restore()
        end
        drawCenteredText(renderer, self.qrCaptionText, qrBoxX + qrBoxSize / 2, qrBoxY + qrBoxSize - (if isPortrait then 10 else 13 * scale))

        -- Left Side: Minimal Prize Info Stack cleanly aligned beside QR Code
        local textLeftX = cardX + (if isPortrait then 16 else 28 * scale)
        drawLeftAlignedText(renderer, self.resultBadgeText, textLeftX, cardY + cardH * 0.20)
        drawLeftAlignedText(renderer, self.resultPrizeTitleText, textLeftX, cardY + cardH * 0.45)
        drawLeftAlignedText(renderer, self.resultDeltaText, textLeftX, cardY + cardH * 0.68)
        drawLeftAlignedText(renderer, self.resultPrizeSubText, textLeftX, cardY + cardH * 0.86)
    end

    -- Luxury Gradient CTA Pill Button
    local btnPath = makeRoundedRect(btnX, btnY, btnW, btnH, btnH / 2)
    if self.phase == 'stealth' then
        local btnGlow = Paint.with({ color = Color.rgba(248, 66, 122, 130), feather = 18 * scale, blendMode = 'additive' })
        renderer:drawPath(btnPath, btnGlow)
        local btnGrad = Paint.with({
            gradient = Gradient.linear(Vector.xy(btnX, btnY), Vector.xy(btnX + btnW, btnY + btnH), {
                { position = 0.0, color = Color.rgb(248, 72, 128) },
                { position = 0.55, color = Color.rgb(218, 42, 98) },
                { position = 1.0, color = Color.rgb(166, 36, 122) },
            }),
        })
        renderer:drawPath(btnPath, btnGrad)
        self.strokePaint.thickness = 1.5
        self.strokePaint.color = Color.rgba(255, 212, 228, 175)
        renderer:drawPath(btnPath, self.strokePaint)
    elseif self.phase == 'charging' then
        local btnGrad = Paint.with({
            gradient = Gradient.linear(Vector.xy(btnX, btnY), Vector.xy(btnX, btnY + btnH), {
                { position = 0.0, color = Color.rgba(46, 54, 108, 210) },
                { position = 1.0, color = Color.rgba(24, 28, 62, 215) },
            }),
        })
        renderer:drawPath(btnPath, btnGrad)
        self.strokePaint.thickness = 1.4
        self.strokePaint.color = Color.rgba(148, 190, 255, 135)
        renderer:drawPath(btnPath, self.strokePaint)
    else
        local btnGlow = Paint.with({ color = Color.rgba(255, 206, 112, 115), feather = 18 * scale, blendMode = 'additive' })
        renderer:drawPath(btnPath, btnGlow)
        local btnGrad = Paint.with({
            gradient = Gradient.linear(Vector.xy(btnX, btnY), Vector.xy(btnX + btnW, btnY + btnH), {
                { position = 0.0, color = Color.rgb(255, 240, 192) },
                { position = 0.48, color = Color.rgb(250, 202, 114) },
                { position = 1.0, color = Color.rgb(226, 158, 72) },
            }),
        })
        renderer:drawPath(btnPath, btnGrad)
        self.strokePaint.thickness = 1.5
        self.strokePaint.color = Color.rgba(255, 252, 234, 195)
        renderer:drawPath(btnPath, self.strokePaint)
    end
    drawCenteredText(renderer, self.ctaButtonText, cx, btnY + btnH / 2)
end

function pointerDown(self: App, event: PointerEvent)
    local px = event.position.x
    local py = event.position.y

    -- Invisible Top-Left Staff Double-Tap Hotzone (on store watermark area, away from top-right sound button!)
    if px <= 160 and py <= 52 then
        if self.elapsedTotal - self.lastCornerTapTime <= 0.6 then
            self.lastCornerTapTime = -10
            triggerResult(self, targetSecondsOf(self))
            return
        end
        self.lastCornerTapTime = self.elapsedTotal
        return
    end

    if self.phase == 'idle' then
        startChallenge(self)
    elseif self.phase == 'stealth' then
        triggerResult(self, self.runTime)
    elseif self.phase == 'charging' then
        if self.runTime >= 0.45 then
            triggerResult(self, self.runTime)
        end
    elseif self.phase == 'result' then
        if self.resultAnimTime >= 0.45 then
            startChallenge(self)
        end
    end
end

return function(context: Context): Layout<App>
    return {
        config = nil,
        outfitBold = nil,
        cjkExtraBold = nil,
        cjkBold = nil,
        cjkMedium = nil,
        qrImage = nil,
        qrSampler = nil,
        size = Vector.xy(1080, 720),
        seed = 20261225,
        phase = 'idle',
        elapsedTotal = 0,
        runTime = 0,
        stoppedTime = 0,
        deltaTime = 0,
        prizeTier = 3,
        isGrandPrize = false,
        resultAnimTime = 0,
        stealthFade = 1,
        orbChargePulse = 0,
        flashAlpha = 0,
        shakeTime = 0,
        shakeMag = 0,
        burstWave = 0,
        lastCornerTapTime = -10,
        lastTickSec = 0,
        soundCounter = 0,
        lastClockStr = '',
        clockText = nil,
        clockGlowText = nil,
        clockSizePx = 86,
        headerTitleText = nil,
        storeNoteText = nil,
        ctaButtonText = nil,
        resultBadgeText = nil,
        resultPrizeTitleText = nil,
        resultPrizeSubText = nil,
        resultDeltaText = nil,
        qrCaptionText = nil,
        textDirty = true,
        lastLayoutKey = 0,
        unitCircle = Path.new(),
        starPath = Path.new(),
        fillPaint = Paint.new(),
        addFillPaint = Paint.new(),
        strokePaint = Paint.new(),
        glowStrokePaint = Paint.new(),
        particles = {},
        bokeh = {},
        rings = {},
        init = init,
        resize = resize,
        update = update,
        advance = advance,
        draw = draw,
        pointerDown = pointerDown,
    }
end
