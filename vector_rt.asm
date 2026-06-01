// =====================================================================
//  VECTOR REALTIME - obracajacy sie szescian liczony NA ZYWO
//  (C64 / KickAssembler)
//
//  W przeciwienstwie do vector.asm (tablice dla kazdej klatki),
//  tu obrot i perspektywa liczone sa w runtime:
//   - tablica sinus (Q6), katy ax/ay rosna co klatke
//   - szybkie mnozenie ZNAKOWE przez tablice cwierckwadratow
//     a*b = sqr[|a|+|b|] - sqr[||a|-|b||]   (parzystosc -> wynik dokladny)
//   - perspektywa przez tablice odwrotnosci 1/z
//   - sztuczka bazy: 3 obrocone osie -> 8 wierzcholkow to same dodawania
//  Caly pipeline zwalidowany bit-w-bit (wszystkie katy -> brak overflow,
//  brak wyjscia poza ekran). Double buffering = bez migania.
// =====================================================================

.const COLOR   = $d800
.const RASTER  = $fc
.const DOTCHAR = $51
.const CX = 20
.const CY = 12
.const DIST = 96                // Q5, odleglosc kamery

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
// --- zero page: matematyka 3D ---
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
.const ei      = $2e

.const vxScreen = $c000         // 8 bajtow
.const vyScreen = $c008         // 8 bajtow
.const zcArr    = $c010         // 8 bajtow - glebia per wierzcholek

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

        // --- cos/sin biezacych katow (Q6) ---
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

        // --- kolumny macierzy obrotu (skalowane do Q5) ---
        // c0x = cy>>1
        lda cyv
        Asr1()
        sta c0x
        // c2x = sy>>1
        lda syv
        Asr1()
        sta c2x
        // c1y = cx>>1
        lda cxv
        Asr1()
        sta c1y
        // c1z = sx>>1
        lda sxv
        Asr1()
        sta c1z
        // c0y = (sx*sy >>6) >>1
        lda sxv
        sta mulb
        lda syv
        jsr mul
        jsr asr6
        Asr1()
        sta c0y
        // c0z = -(cx*sy >>6) >>1
        lda cxv
        sta mulb
        lda syv
        jsr mul
        jsr asr6
        jsr negA
        Asr1()
        sta c0z
        // c2y = -(sx*cy >>6) >>1
        lda sxv
        sta mulb
        lda cyv
        jsr mul
        jsr asr6
        jsr negA
        Asr1()
        sta c2y
        // c2z = (cx*cy >>6) >>1
        lda cxv
        sta mulb
        lda cyv
        jsr mul
        jsr asr6
        Asr1()
        sta c2z

        // --- 8 wierzcholkow ---
        Vertex(-1,-1,-1, 0)
        Vertex( 1,-1,-1, 1)
        Vertex( 1, 1,-1, 2)
        Vertex(-1, 1,-1, 3)
        Vertex(-1,-1, 1, 4)
        Vertex( 1,-1, 1, 5)
        Vertex( 1, 1, 1, 6)
        Vertex(-1, 1, 1, 7)

        // --- 12 krawedzi z cieniowaniem wg glebi ---
        lda #$00
        sta ei
edgeLp:
        // kolor = COLTAB[(zc[a]+zc[b])/2]
        ldx ei
        ldy edgeA,x
        lda zcArr,y
        ldy edgeB,x
        clc
        adc zcArr,y
        ror                     // srednia (9-bit -> /2 z carry)
        tax
        lda COLTAB,x
        sta col
        // koncowki
        ldx ei
        ldy edgeA,x
        lda vxScreen,y
        sta x0
        lda vyScreen,y
        sta y0
        ldx ei
        ldy edgeB,x
        lda vxScreen,y
        sta x1
        lda vyScreen,y
        sta y1
        jsr drawLine
        inc ei
        lda ei
        cmp #12
        bne edgeLp

        // --- flip + obrot ---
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
        adc #4                  // ax += 4 (szybciej, jak stary)
        sta ax
        lda ay
        clc
        adc #6                  // ay += 6
        sta ay
        jmp frame

// =====================================================================
//  mul - znakowe a*b -> 16-bit (prodlo/prodhi). A=a, mulb=b.
//        a*b = sqr[|a|+|b|] - sqr[||a|-|b||], znak na koncu.
// =====================================================================
mul:
        sta tmpa                // a
        bpl muUaPos
        eor #$ff
        clc
        adc #$01
muUaPos:
        sta ua                  // |a|
        lda mulb
        bpl muUbPos
        eor #$ff
        clc
        adc #$01
muUbPos:
        sta ub                  // |b|
        lda ua
        clc
        adc ub
        tax                     // |a|+|b|
        lda ua
        sec
        sbc ub
        bcs muDpos
        eor #$ff
        clc
        adc #$01                // ||a|-|b||
muDpos:
        tay
        lda SQR_LO,x
        sec
        sbc SQR_LO,y
        sta prodlo
        lda SQR_HI,x
        sbc SQR_HI,y
        sta prodhi
        // znak: a^b ujemny -> negacja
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

// asr6 - arytmetyczne przesuniecie prodlo/prodhi o 6 w prawo; wynik w A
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

// negA - negacja A (two's complement)
negA:
        eor #$ff
        clc
        adc #$01
        rts

// =====================================================================
//  MAKRA
// =====================================================================
// Asr1 - arytmetyczne >>1 akumulatora
.macro Asr1() {
        cmp #$80
        ror
}

// Vertex - liczy ekranowa pozycje wierzcholka (ex,ey,ez = +-1) -> idx
.macro Vertex(ex, ey, ez, idx) {
        // X = ex*c0x + ez*c2x
        lda #$00
        .if (ex > 0) { clc; adc c0x } else { sec; sbc c0x }
        .if (ez > 0) { clc; adc c2x } else { sec; sbc c2x }
        sta vX
        // Y = ex*c0y + ey*c1y + ez*c2y
        lda #$00
        .if (ex > 0) { clc; adc c0y } else { sec; sbc c0y }
        .if (ey > 0) { clc; adc c1y } else { sec; sbc c1y }
        .if (ez > 0) { clc; adc c2y } else { sec; sbc c2y }
        sta vY
        // Z = ex*c0z + ey*c1z + ez*c2z ; zc = Z + DIST
        lda #$00
        .if (ex > 0) { clc; adc c0z } else { sec; sbc c0z }
        .if (ey > 0) { clc; adc c1z } else { sec; sbc c1z }
        .if (ez > 0) { clc; adc c2z } else { sec; sbc c2z }
        clc
        adc #DIST
        tax
        stx zcArr + idx         // glebia wierzcholka (do cieniowania)
        lda RECIP,x
        sta recipv
        // ox = (vX * recip) >> 8 ; screen_x = CX + ox
        sta mulb
        lda vX
        jsr mul
        lda prodhi
        clc
        adc #CX
        sta vxScreen + idx
        // oy = (vY * recip) >> 8 ; oy -= oy>>2 ; screen_y = CY - oy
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
        sta oy2                 // oy>>2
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
//  setBuf / clearBuf / drawLine / plotCell - silnik z tunnel/starfield2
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

drawLine:
        lda x1
        sec
        sbc x0
        bcs dlXpos
        eor #$ff
        clc
        adc #$01
        sta dx
        lda #$ff
        sta sxd
        jmp dlY
dlXpos:
        sta dx
        lda #$01
        sta sxd
dlY:
        lda y1
        sec
        sbc y0
        bcs dlYpos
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
        jmp dlInit
dlYpos:
        sta dy
        sec
        lda #$00
        sbc dy
        sta dy
        lda #$01
        sta syd
dlInit:
        lda dx
        clc
        adc dy
        sta err
dlLoop:
        jsr plotCell
        lda x0
        cmp x1
        bne dlStep
        lda y0
        cmp y1
        bne dlStep
        rts
dlStep:
        lda err
        asl
        sta e2
        lda e2
        sec
        sbc dy
        bvc !+
        eor #$80
!:      bmi dlSkipX
        lda err
        clc
        adc dy
        sta err
        lda x0
        clc
        adc sxd
        sta x0
dlSkipX:
        lda dx
        sec
        sbc e2
        bvc !+
        eor #$80
!:      bmi dlSkipY
        lda err
        clc
        adc dx
        sta err
        lda y0
        clc
        adc syd
        sta y0
dlSkipY:
        jmp dlLoop

plotCell:
        ldy y0
        lda rowLo,y
        clc
        adc x0
        sta sp
        sta cpl
        lda rowHi,y
        adc #$00
        sta rhTmp
        clc
        adc scrAdd
        sta sp+1
        lda rhTmp
        clc
        adc #$d4
        sta cpl+1
        ldy #$00
        lda #DOTCHAR
        sta (sp),y
        lda col
        sta (cpl),y
        rts

// =====================================================================
//  TABLICE
// =====================================================================
SIN:    .fill 256, round(64 * sin(i*2*PI/256))
RECIP:  .fill 256, round(4800 / max(i,1))   // wieksza skala = wiekszy szescian

// kolor wg glebi zc (blizej=mniejsze zc=jasniej), jak w vector.asm
.function depthColor(zc) {
        .var c = $06                    // niebieski (najdalej)
        .if (zc < 118) { .eval c = $0e }   // jasnoniebieski
        .if (zc < 100) { .eval c = $03 }   // cyjan
        .if (zc <  82) { .eval c = $01 }   // bialy (najblizej)
        .return c
}
COLTAB: .fill 256, depthColor(i)
SQR_LO: .fill 256, <floor(i*i/4)
SQR_HI: .fill 256, >floor(i*i/4)

edgeA:  .byte 0,1,2,3, 4,5,6,7, 0,1,2,3
edgeB:  .byte 1,2,3,0, 5,6,7,4, 4,5,6,7

rowLo:  .fill 25, <($0400 + i*40)
rowHi:  .fill 25, >($0400 + i*40)
