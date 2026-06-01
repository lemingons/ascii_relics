// =====================================================================
//  STARFIELD 3D v2 - warp ze SMUGAMI + DOUBLE BUFFERING (C64 / KickAss)
//
//  Ruch jak v1: gwiazda = pozycja ekranowa 16-bit staloprzecinkowa,
//  sx += sx>>SHIFT (przyspieszanie od srodka, bez dzielenia).
//  Smuga = linia (poprzednia)->(nowa) pozycja (Bresenham).
//
//  DOUBLE BUFFERING (lek na miganie przy gestym obrazie):
//   - dwa ekrany w banku VIC 0: $0400 i $0800
//   - rysujemy CALA klatke w ukrytym buforze, potem na pustym rastrze
//     przelaczamy $d018 -> widoczny ekran nigdy nie jest "w polowie"
//   - kasowanie = pelne czyszczenie bufora przed rysowaniem (proste,
//     pewne; mamy cala ramke czasu bo nie scigamy sie z rasterem)
//   - color RAM ($d800) jest wspolny dla obu ekranow - OK, bo puste
//     komorki to spacje (kolor niewidoczny)
// =====================================================================

.const COLOR   = $d800
.const RASTER  = $fc

.const CX = 20
.const CY = 12
.const N  = 64

.var SHIFT = 2

// --- zero page ---
.const sp      = $02            // ($02/$03) wskaznik ekranu (aktywny bufor)
.const cpl     = $04            // ($04/$05) wskaznik color RAM
.const seed    = $06
.const nx      = $07
.const ny      = $08
.const dist    = $09
.const col     = $0a
.const chr     = $0b
.const x0      = $0c
.const y0      = $0d
.const x1      = $0e
.const y1      = $0f
.const dx      = $10
.const dy      = $11
.const sxd     = $12
.const syd     = $13
.const err     = $14
.const e2      = $15
.const si      = $16
.const tmphi   = $17
.const tmplo   = $18
.const scrAdd  = $19            // 0 dla $0400, 4 dla $0800 (offset hi)
.const rhTmp   = $1a
.const dbuf    = $1b            // 0 -> rysuj $0400 / 1 -> rysuj $0800
.const showD018= $1c            // wartosc $d018 do pokazania narysowanego

// =====================================================================
*= $0801 "Basic Upstart"
BasicUpstart(start)

*= $1000 "Main Program"
start:
        sei
        lda #$00
        sta $d020
        sta $d021

        // wyczysc oba bufory
        lda #$01
        sta dbuf
        jsr setBuf
        jsr clearBuf            // $0800
        lda #$00
        sta dbuf
        jsr setBuf
        jsr clearBuf            // $0400
        // pokaz $0400, rysuj najpierw do ukrytego $0800
        lda #$14
        sta $d018
        lda #$01
        sta dbuf
        jsr setBuf

        lda #$a5
        sta seed

        // rozrzuc gwiazdy + zapisz pozycje startowa
        ldx #$00
initS:
        jsr rnd
        sta sxLo,x
        jsr rnd
        and #$1f
        sec
        sbc #16
        sta sxHi,x
        jsr rnd
        sta syLo,x
        jsr rnd
        and #$0f
        sec
        sbc #8
        sta syHi,x
        lda sxHi,x
        clc
        adc #CX
        sta pxArr,x
        lda syHi,x
        clc
        adc #CY
        sta pyArr,x
        inx
        cpx #N
        bne initS

// =====================================================================
//  PETLA GLOWNA
// =====================================================================
frame:
        jsr clearBuf            // wyczysc ukryty (rysowany) bufor

        lda #$00
        sta si
starLoop:
        ldx si
        Accel(sxHi, sxLo)
        Accel(syHi, syLo)

        lda sxHi,x
        clc
        adc #CX
        sta nx
        cmp #40
        bcs doRecycle
        lda syHi,x
        clc
        adc #CY
        sta ny
        cmp #25
        bcs doRecycle

        // znak/kolor wg odleglosci
        lda sxHi,x
        bpl slAbsX
        eor #$ff
        clc
        adc #$01
slAbsX:
        sta dist
        lda syHi,x
        bpl slAbsY
        eor #$ff
        clc
        adc #$01
slAbsY:
        clc
        adc dist
        sta dist
        lda #$2e
        sta chr
        lda #$06
        sta col
        lda dist
        cmp #6
        bcc slEnds
        lda #$2a
        sta chr
        lda #$0e
        sta col
        lda dist
        cmp #13
        bcc slEnds
        lda #$51
        sta chr
        lda #$01
        sta col
slEnds:
        lda pxArr,x
        sta x0
        lda pyArr,x
        sta y0
        lda nx
        sta x1
        lda ny
        sta y1
        jsr drawLine

        ldx si
        lda nx
        sta pxArr,x
        lda ny
        sta pyArr,x
        jmp nextStar
doRecycle:
        jsr recycleStar
nextStar:
        inc si
        lda si
        cmp #N
        beq flip
        jmp starLoop

flip:
        // czekaj na pusty raster i przelacz na narysowany bufor
wait:
        lda $d012
        cmp #RASTER
        bne wait
        lda showD018
        sta $d018
        // zamien bufory
        lda dbuf
        eor #$01
        sta dbuf
        jsr setBuf
        jmp frame

// =====================================================================
//  setBuf - konfiguruje rysowanie do bufora wg 'dbuf'
//           (offset hi, cele czyszczenia, wartosc $d018 do pokazania)
// =====================================================================
setBuf:
        lda dbuf
        bne sbB
        // $0400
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
        // $0800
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

// =====================================================================
//  clearBuf - czysci 1000 bajtow rysowanego bufora (high-bajty patchowane)
// =====================================================================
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
//  drawLine - linia (x0,y0)-(x1,y1), znak 'chr', kolor 'col'
//             (nie uzywa X - zachowuje indeks gwiazdy)
// =====================================================================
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

// =====================================================================
//  plotCell - rysuje 'chr'/'col' w (x0,y0) do aktywnego bufora.
//             ekran hi = rowHi + scrAdd ; color RAM hi = rowHi + $d4
// =====================================================================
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
        lda chr
        sta (sp),y
        lda col
        sta (cpl),y
        rts

// =====================================================================
//  recycleStar - narodziny blisko srodka z gwarantowana predkoscia
// =====================================================================
recycleStar:
        jsr rnd
        and #$7f
        clc
        adc #32
        sta tmplo
        jsr rnd
        and #$80
        beq rcXpos
        lda #$00
        sec
        sbc tmplo
        sta sxLo,x
        lda #$ff
        sta sxHi,x
        jmp rcY
rcXpos:
        lda tmplo
        sta sxLo,x
        lda #$00
        sta sxHi,x
rcY:
        jsr rnd
        and #$7f
        clc
        adc #32
        sta tmplo
        jsr rnd
        and #$80
        beq rcYpos
        lda #$00
        sec
        sbc tmplo
        sta syLo,x
        lda #$ff
        sta syHi,x
        jmp rcDone
rcYpos:
        lda tmplo
        sta syLo,x
        lda #$00
        sta syHi,x
rcDone:
        lda sxHi,x
        clc
        adc #CX
        sta pxArr,x
        lda syHi,x
        clc
        adc #CY
        sta pyArr,x
        rts

// =====================================================================
//  rnd - 8-bitowy LFSR (X zachowany)
// =====================================================================
rnd:
        lda seed
        asl
        bcc rndNoEor
        eor #$1d
rndNoEor:
        sta seed
        rts

// =====================================================================
//  MAKRO: sx += sx >> SHIFT  (16-bit, ze znakiem), ,x
// =====================================================================
.macro Accel(hiArr, loArr) {
        lda hiArr,x
        sta tmphi
        lda loArr,x
        sta tmplo
        ldy #SHIFT
!:      lda tmphi
        cmp #$80
        ror tmphi
        ror tmplo
        dey
        bne !-
        lda loArr,x
        clc
        adc tmplo
        sta loArr,x
        lda hiArr,x
        adc tmphi
        sta hiArr,x
}

// =====================================================================
//  DANE
// =====================================================================
sxLo:  .fill N, 0
sxHi:  .fill N, 0
syLo:  .fill N, 0
syHi:  .fill N, 0
pxArr: .fill N, 0
pyArr: .fill N, 0

// adresy wierszy liczone dla bazy $0400; bufor $0800 = +scrAdd na hi
rowLo: .fill 25, <($0400 + i*40)
rowHi: .fill 25, >($0400 + i*40)
