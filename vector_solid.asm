// =====================================================================
//  VECTOR SOLID - wypelniony, obracajacy sie szescian (realtime)
//  (C64 / KickAssembler)
//
//  Bazuje na vector_rt (obrot+perspektywa liczone na zywo), ale rysuje
//  WYPELNIONE sciany zamiast krawedzi:
//   - 6 scian, BACKFACE CULLING przez znak z-skladowej normalnej 3D:
//     n_z = (X1-X0)(Y2-Y0) - (Y1-Y0)(X2-X0)  (z obroconych wsp. 3D)
//     widoczna gdy n_z < 0. Szescian wypukly -> widoczne sciany sie nie
//     nakladaja, wiec NIE trzeba sortowac glebi (painter zbedny).
//   - kazda widoczna sciana wypelniana skanlinia po skanlini:
//     4 krawedzie Bresenhamem aktualizuja xmin[y]/xmax[y], potem fill.
//   - double buffering -> bez migania.
//  Cull i wypelnianie zwalidowane offline (1-3 sciany, 0 poza ekranem).
// =====================================================================

.const COLOR  = $d800
.const RASTER = $fc
.const CX = 20
.const CY = 12
.const DIST = 96

// --- zero page: silnik rysowania / double buffer ---
.const sp      = $02
.const cpl     = $04
.const x0      = $06
.const y0      = $07
.const x1      = $08
.const y1      = $09
.const col     = $0a
.const dx      = $0b
.const dy      = $0c
.const sxd     = $0d
.const syd     = $0e
.const err     = $0f
.const e2      = $10
.const scrAdd  = $11
.const rhTmp   = $12
.const dbuf    = $13
.const showD018= $14
// --- math 3D ---
.const ax      = $15
.const ay      = $16
.const mulb    = $17
.const prodlo  = $18
.const prodhi  = $19
.const ua      = $1a
.const ub      = $1b
.const tmpa    = $1c
.const cyv     = $1d
.const syv     = $1e
.const cxv     = $1f
.const sxv     = $20
.const c0x     = $21
.const c0y     = $22
.const c0z     = $23
.const c1y     = $24
.const c1z     = $25
.const c2x     = $26
.const c2y     = $27
.const c2z     = $28
.const vX      = $29
.const vY      = $2a
.const oytmp   = $2b
.const oy2     = $2c
.const recipv  = $2d
// --- solid ---
.const faceI   = $2e
.const fbase   = $2f
.const yrow    = $30
.const xmaxt   = $31
.const t1lo    = $32
.const t1hi    = $33
.const X0t     = $34
.const Y0t     = $35
.const X1t     = $36
.const Y1t     = $37
.const X2t     = $38
.const Y2t     = $39
.const sv0x=$3a
.const sv0y=$3b
.const sv1x=$3c
.const sv1y=$3d
.const sv2x=$3e
.const sv2y=$3f
.const sv3x=$40
.const sv3y=$41

// --- RAM ---
.const vxScreen = $c000         // 8
.const vyScreen = $c008         // 8
.const vxx      = $c010         // 8  (3D X, Q5)
.const vyy      = $c018         // 8  (3D Y, Q5)
.const xmin     = $c020         // 25
.const xmax     = $c040         // 25

// =====================================================================
*= $0801 "Basic Upstart"
BasicUpstart(start)

*= $1000 "Main"
start:
        sei
        lda #$00
        sta $d020
        sta $d021

        lda #$01
        sta dbuf
        jsr setBuf
        jsr clearBuf
        lda #$00
        sta dbuf
        jsr setBuf
        jsr clearBuf
        lda #$14
        sta $d018
        lda #$01
        sta dbuf
        jsr setBuf

        lda #$00
        sta ax
        sta ay

// =====================================================================
//  PETLA GLOWNA
// =====================================================================
frame:
        jsr clearBuf

        // cos/sin biezacych katow (Q6)
        ldx ay
        lda SIN,x
        sta syv
        lda ay
        clc
        adc #64
        tax
        lda SIN,x
        sta cyv
        ldx ax
        lda SIN,x
        sta sxv
        lda ax
        clc
        adc #64
        tax
        lda SIN,x
        sta cxv

        // kolumny macierzy (Q5)
        lda cyv
        Asr1()
        sta c0x
        lda syv
        Asr1()
        sta c2x
        lda cxv
        Asr1()
        sta c1y
        lda sxv
        Asr1()
        sta c1z
        lda sxv
        sta mulb
        lda syv
        jsr mul
        jsr asr6
        Asr1()
        sta c0y
        lda cxv
        sta mulb
        lda syv
        jsr mul
        jsr asr6
        jsr negA
        Asr1()
        sta c0z
        lda sxv
        sta mulb
        lda cyv
        jsr mul
        jsr asr6
        jsr negA
        Asr1()
        sta c2y
        lda cxv
        sta mulb
        lda cyv
        jsr mul
        jsr asr6
        Asr1()
        sta c2z

        // 8 wierzcholkow (zapisuje 3D X,Y oraz ekran)
        Vertex(-1,-1,-1, 0)
        Vertex( 1,-1,-1, 1)
        Vertex( 1, 1,-1, 2)
        Vertex(-1, 1,-1, 3)
        Vertex(-1,-1, 1, 4)
        Vertex( 1,-1, 1, 5)
        Vertex( 1, 1, 1, 6)
        Vertex(-1, 1, 1, 7)

        // 6 scian: cull + fill
        lda #$00
        sta faceI
faceLoop:
        jsr cullFace
        bcc faceSkip
        jsr fillFace
faceSkip:
        inc faceI
        lda faceI
        cmp #6
        bne faceLoop

        // flip + obrot
wait:
        lda $d012
        cmp #RASTER
        bne wait
        lda showD018
        sta $d018
        lda dbuf
        eor #$01
        sta dbuf
        jsr setBuf

        lda ax
        clc
        adc #4
        sta ax
        lda ay
        clc
        adc #6
        sta ay
        jmp frame

// =====================================================================
//  cullFace - front (carry set) gdy n_z<0, wpp back (carry clear)
// =====================================================================
cullFace:
        lda faceI
        asl
        asl
        sta fbase
        tax
        ldy faceV,x
        lda vxx,y
        sta X0t
        lda vyy,y
        sta Y0t
        inx
        ldy faceV,x
        lda vxx,y
        sta X1t
        lda vyy,y
        sta Y1t
        inx
        ldy faceV,x
        lda vxx,y
        sta X2t
        lda vyy,y
        sta Y2t
        // term1 = (X1-X0)*(Y2-Y0)
        lda Y2t
        sec
        sbc Y0t
        sta mulb
        lda X1t
        sec
        sbc X0t
        jsr mul
        lda prodlo
        sta t1lo
        lda prodhi
        sta t1hi
        // term2 = (Y1-Y0)*(X2-X0)
        lda X2t
        sec
        sbc X0t
        sta mulb
        lda Y1t
        sec
        sbc Y0t
        jsr mul
        // n_z = term1 - term2  (sprawdz znak high)
        lda t1lo
        sec
        sbc prodlo
        lda t1hi
        sbc prodhi
        bmi cullFront
        clc
        rts
cullFront:
        sec
        rts

// =====================================================================
//  fillFace - wypelnia widoczna sciane (faceI) skanlinia po skanlini
// =====================================================================
fillFace:
        // reset xmin/xmax
        ldx #24
ffReset:
        lda #$ff
        sta xmin,x
        lda #$00
        sta xmax,x
        dex
        bpl ffReset
        // kolor sciany
        ldx faceI
        lda fcol,x
        sta col
        // wczytaj 4 wierzcholki ekranowe sciany
        ldx fbase
        ldy faceV,x
        lda vxScreen,y
        sta sv0x
        lda vyScreen,y
        sta sv0y
        inx
        ldy faceV,x
        lda vxScreen,y
        sta sv1x
        lda vyScreen,y
        sta sv1y
        inx
        ldy faceV,x
        lda vxScreen,y
        sta sv2x
        lda vyScreen,y
        sta sv2y
        inx
        ldy faceV,x
        lda vxScreen,y
        sta sv3x
        lda vyScreen,y
        sta sv3y
        // 4 krawedzie -> xmin/xmax
        lda sv0x
        sta x0
        lda sv0y
        sta y0
        lda sv1x
        sta x1
        lda sv1y
        sta y1
        jsr spanEdge
        lda sv1x
        sta x0
        lda sv1y
        sta y0
        lda sv2x
        sta x1
        lda sv2y
        sta y1
        jsr spanEdge
        lda sv2x
        sta x0
        lda sv2y
        sta y0
        lda sv3x
        sta x1
        lda sv3y
        sta y1
        jsr spanEdge
        lda sv3x
        sta x0
        lda sv3y
        sta y0
        lda sv0x
        sta x1
        lda sv0y
        sta y1
        jsr spanEdge
        // wypelnij wiersze
        lda #$00
        sta yrow
ffRow:
        ldx yrow
        lda xmin,x
        cmp #$ff
        beq ffNext
        // sp = bufor[yrow], cpl = colorRAM[yrow]
        lda rowLo,x
        sta sp
        sta cpl
        lda rowHi,x
        clc
        adc scrAdd
        sta sp+1
        lda rowHi,x
        clc
        adc #$d4
        sta cpl+1
        ldy xmin,x
        lda xmax,x
        sta xmaxt
ffSpan:
        lda #$a0
        sta (sp),y
        lda col
        sta (cpl),y
        cpy xmaxt
        beq ffNext
        iny
        jmp ffSpan
ffNext:
        inc yrow
        lda yrow
        cmp #25
        bne ffRow
        rts

// =====================================================================
//  spanEdge - Bresenham (x0,y0)-(x1,y1), aktualizuje xmin/xmax per wiersz
// =====================================================================
spanEdge:
        lda x1
        sec
        sbc x0
        bcs seXpos
        eor #$ff
        clc
        adc #$01
        sta dx
        lda #$ff
        sta sxd
        jmp seY
seXpos:
        sta dx
        lda #$01
        sta sxd
seY:
        lda y1
        sec
        sbc y0
        bcs seYpos
        eor #$ff
        clc
        adc #$01
        sta dy
        sec
        lda #$00
        sbc dy
        sta dy
        lda #$ff
        sta syd
        jmp seInit
seYpos:
        sta dy
        sec
        lda #$00
        sbc dy
        sta dy
        lda #$01
        sta syd
seInit:
        lda dx
        clc
        adc dy
        sta err
seLoop:
        jsr spanPlot
        lda x0
        cmp x1
        bne seStep
        lda y0
        cmp y1
        bne seStep
        rts
seStep:
        lda err
        asl
        sta e2
        lda e2
        sec
        sbc dy
        bvc !+
        eor #$80
!:      bmi seSkipX
        lda err
        clc
        adc dy
        sta err
        lda x0
        clc
        adc sxd
        sta x0
seSkipX:
        lda dx
        sec
        sbc e2
        bvc !+
        eor #$80
!:      bmi seSkipY
        lda err
        clc
        adc dx
        sta err
        lda y0
        clc
        adc syd
        sta y0
seSkipY:
        jmp seLoop

// spanPlot - aktualizuje xmin[y0]/xmax[y0] wartoscia x0
spanPlot:
        ldy y0
        lda x0
        cmp xmin,y
        bcs spNoMin
        sta xmin,y
spNoMin:
        lda x0
        cmp xmax,y
        bcc spNoMax
        sta xmax,y
spNoMax:
        rts

// =====================================================================
//  mul / asr6 / negA - jak w vector_rt
// =====================================================================
mul:
        sta tmpa
        bpl muUaPos
        eor #$ff
        clc
        adc #$01
muUaPos:
        sta ua
        lda mulb
        bpl muUbPos
        eor #$ff
        clc
        adc #$01
muUbPos:
        sta ub
        lda ua
        clc
        adc ub
        tax
        lda ua
        sec
        sbc ub
        bcs muDpos
        eor #$ff
        clc
        adc #$01
muDpos:
        tay
        lda SQR_LO,x
        sec
        sbc SQR_LO,y
        sta prodlo
        lda SQR_HI,x
        sbc SQR_HI,y
        sta prodhi
        lda tmpa
        eor mulb
        bpl muDone
        sec
        lda #$00
        sbc prodlo
        sta prodlo
        lda #$00
        sbc prodhi
        sta prodhi
muDone:
        rts

asr6:
        ldx #$06
asr6L:
        lda prodhi
        cmp #$80
        ror prodhi
        ror prodlo
        dex
        bne asr6L
        lda prodlo
        rts

negA:
        eor #$ff
        clc
        adc #$01
        rts

// =====================================================================
//  MAKRA
// =====================================================================
.macro Asr1() {
        cmp #$80
        ror
}

.macro Vertex(ex, ey, ez, idx) {
        // X (3D, Q5)
        lda #$00
        .if (ex > 0) { clc; adc c0x } else { sec; sbc c0x }
        .if (ez > 0) { clc; adc c2x } else { sec; sbc c2x }
        sta vX
        sta vxx + idx
        // Y (3D, Q5)
        lda #$00
        .if (ex > 0) { clc; adc c0y } else { sec; sbc c0y }
        .if (ey > 0) { clc; adc c1y } else { sec; sbc c1y }
        .if (ez > 0) { clc; adc c2y } else { sec; sbc c2y }
        sta vY
        sta vyy + idx
        // Z + DIST -> zc
        lda #$00
        .if (ex > 0) { clc; adc c0z } else { sec; sbc c0z }
        .if (ey > 0) { clc; adc c1z } else { sec; sbc c1z }
        .if (ez > 0) { clc; adc c2z } else { sec; sbc c2z }
        clc
        adc #DIST
        tax
        lda RECIP,x
        sta recipv
        // ox = (vX*recip)>>8 ; screen x = CX + ox
        sta mulb
        lda vX
        jsr mul
        lda prodhi
        clc
        adc #CX
        sta vxScreen + idx
        // oy = (vY*recip)>>8 ; oy -= oy>>2 ; screen y = CY - oy
        lda recipv
        sta mulb
        lda vY
        jsr mul
        lda prodhi
        sta oytmp
        cmp #$80
        ror
        cmp #$80
        ror
        sta oy2
        lda oytmp
        sec
        sbc oy2
        sta oytmp
        lda #CY
        sec
        sbc oytmp
        sta vyScreen + idx
}

// =====================================================================
//  setBuf / clearBuf - double buffering $0400/$0800
// =====================================================================
setBuf:
        lda dbuf
        bne sbB
        lda #$00
        sta scrAdd
        lda #$04
        sta cb0+2
        lda #$05
        sta cb1+2
        lda #$06
        sta cb2+2
        sta cb3+2
        lda #$14
        sta showD018
        rts
sbB:
        lda #$04
        sta scrAdd
        lda #$08
        sta cb0+2
        lda #$09
        sta cb1+2
        lda #$0a
        sta cb2+2
        sta cb3+2
        lda #$24
        sta showD018
        rts

clearBuf:
        ldx #$00
        lda #$20
cbL:
cb0:    sta $0400,x
cb1:    sta $0500,x
cb2:    sta $0600,x
cb3:    sta $06e8,x
        inx
        bne cbL
        rts

// =====================================================================
//  TABLICE
// =====================================================================
SIN:    .fill 256, round(64 * sin(i*2*PI/256))
RECIP:  .fill 256, round(4800 / max(i,1))
SQR_LO: .fill 256, <floor(i*i/4)
SQR_HI: .fill 256, >floor(i*i/4)

// sciany (CCW na zewnatrz) i ich kolory
faceV:  .byte 3,2,1,0,  6,7,4,5,  7,3,0,4,  2,6,5,1,  7,6,2,3,  0,1,5,4
fcol:   .byte $01,$03,$07,$05,$0a,$0e

rowLo:  .fill 25, <($0400 + i*40)
rowHi:  .fill 25, >($0400 + i*40)
