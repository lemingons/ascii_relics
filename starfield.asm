// =====================================================================
//  STARFIELD 3D - "warp" gwiazd lecacych na widza (C64 / KickAssembler)
//
//  Trik bez dzielenia: kazda gwiazda to pozycja ekranowa wzgledem srodka
//  w formacie staloprzecinkowym 16-bit (8.8). Co klatke:
//      sx += sx >> SHIFT   (czyli mnozenie przez ~1.125)
//  -> punkty przyspieszaja na zewnatrz od srodka = efekt warp.
//  Czesc calkowita (gorny bajt) to wspolrzedna znaku. Gdy gwiazda
//  wyleci za ekran -> reset blisko srodka (nowe narodziny).
//  Kolor i znak zaleza od odleglosci od srodka (dalej=ciemniej/mniejsze).
// =====================================================================

.const SCREEN  = $0400
.const COLOR   = $d800
.const RASTER  = $fc

.const CX = 20
.const CY = 12
.const N  = 64                  // liczba gwiazd

.var SHIFT = 3                  // przyspieszenie: sx += sx>>SHIFT

// --- zero page ---
.const sp    = $02              // ($02/$03) wskaznik ekranu
.const cpl   = $04              // ($04/$05) wskaznik color RAM
.const seed  = $06              // ziarno LFSR
.const ix    = $07              // wspolrzedna ekranowa X
.const iy    = $08
.const dist  = $09
.const chr   = $0a
.const clr   = $0b
.const tmphi = $10
.const tmplo = $11

// =====================================================================
*= $0801 "Basic Upstart"
BasicUpstart(start)

*= $1000 "Main Program"
start:
        sei
        lda #$00
        sta $d020
        sta $d021

        // czysty ekran
        ldx #$00
clrscr:
        lda #$20
        sta SCREEN+$000,x
        sta SCREEN+$100,x
        sta SCREEN+$200,x
        sta SCREEN+$2e8,x
        inx
        bne clrscr

        lda #$a5
        sta seed

        // --- rozrzuc gwiazdy po ekranie (start) ---
        ldx #$00
initS:
        jsr rnd
        sta sxLo,x
        jsr rnd
        and #$1f                // 0..31
        sec
        sbc #16                 // -16..15 (calkowita czesc X)
        sta sxHi,x
        jsr rnd
        sta syLo,x
        jsr rnd
        and #$0f                // 0..15
        sec
        sbc #8                  // -8..7 (calkowita czesc Y)
        sta syHi,x
        lda #<(SCREEN+999)
        sta pLo,x
        lda #>(SCREEN+999)
        sta pHi,x
        inx
        cpx #N
        bne initS

// =====================================================================
//  PETLA GLOWNA
// =====================================================================
frame:
wait:
        lda $d012
        cmp #RASTER
        bne wait

        ldx #$00
starLoop:
        // --- skasuj poprzednia pozycje ---
        lda pLo,x
        sta sp
        lda pHi,x
        sta sp+1
        ldy #$00
        lda #$20
        sta (sp),y

        // --- przyspiesz: sx += sx>>SHIFT,  sy += sy>>SHIFT ---
        Accel(sxHi, sxLo)
        Accel(syHi, syLo)

        // --- ix = CX + sxHi ; sprawdz czy na ekranie ---
        lda sxHi,x
        clc
        adc #CX
        sta ix
        cmp #40
        bcs recycle             // >=40 (lub ujemne -> zawiniete) = poza
        lda syHi,x
        clc
        adc #CY
        sta iy
        cmp #25
        bcs recycle

        jsr plotStar
        jmp nextStar
recycle:
        jsr recycleStar
nextStar:
        inx
        cpx #N
        beq frameDone
        jmp starLoop
frameDone:
        jmp frame

// =====================================================================
//  plotStar - rysuje gwiazde w (ix,iy); znak/kolor wg odleglosci.
//             X = indeks gwiazdy (zachowany)
// =====================================================================
plotStar:
        // dist = |sxHi| + |syHi|
        lda sxHi,x
        bpl psAbsX
        eor #$ff
        clc
        adc #$01
psAbsX:
        sta dist
        lda syHi,x
        bpl psAbsY
        eor #$ff
        clc
        adc #$01
psAbsY:
        clc
        adc dist
        sta dist

        // domyslnie: daleko (ciemne, kropka)
        lda #$2e                // '.'
        sta chr
        lda #$06                // niebieski
        sta clr
        lda dist
        cmp #6
        bcc psDraw              // dist<6 -> daleko
        lda #$2a                // '*'
        sta chr
        lda #$0e                // jasnoniebieski
        sta clr
        lda dist
        cmp #13
        bcc psDraw              // dist<13 -> srednio
        lda #$51                // pelne kolko (blisko)
        sta chr
        lda #$01                // bialy
        sta clr
psDraw:
        // adres = rowLo[iy] + ix
        ldy iy
        lda rowLo,y
        clc
        adc ix
        sta sp
        lda rowHi,y
        adc #$00
        sta sp+1
        // znak
        ldy #$00
        lda chr
        sta (sp),y
        // kolor
        lda sp
        sta cpl
        lda sp+1
        clc
        adc #$d4
        sta cpl+1
        lda clr
        sta (cpl),y
        // zapamietaj pozycje do skasowania
        lda sp
        sta pLo,x
        lda sp+1
        sta pHi,x
        rts

// =====================================================================
//  recycleStar - nowe narodziny blisko srodka, losowy kierunek.
//                X = indeks gwiazdy (zachowany)
// =====================================================================
recycleStar:
        // --- os X: magnituda 32..159, losowy znak ---
        jsr rnd
        and #$7f
        clc
        adc #32                 // m = 32..159 (gwarantuje sx>>SHIFT >= 1)
        sta tmplo
        jsr rnd
        and #$80
        beq rcXpos
        // ujemny: sx = -m  (hi=$ff, lo=0-m)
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
        // --- os Y: magnituda 32..159, losowy znak ---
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
        // poprzednia pozycja -> nieszkodliwa komorka
        lda #<(SCREEN+999)
        sta pLo,x
        lda #>(SCREEN+999)
        sta pHi,x
        rts

// =====================================================================
//  rnd - 8-bitowy LFSR, zwraca pseudolosowy bajt w A (X zachowany)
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
//  MAKRO: sx += sx >> SHIFT  (16-bit, arytmetyczne, ze znakiem)
//         hiArr/loArr indeksowane przez X
// =====================================================================
.macro Accel(hiArr, loArr) {
        lda hiArr,x
        sta tmphi
        lda loArr,x
        sta tmplo
        ldy #SHIFT
!:      lda tmphi
        cmp #$80                // C = bit znaku -> arytmetyczne >>
        ror tmphi
        ror tmplo
        dey
        bne !-
        // sx += delta(tmphi:tmplo)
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
sxLo: .fill N, 0
sxHi: .fill N, 0
syLo: .fill N, 0
syHi: .fill N, 0
pLo:  .fill N, 0
pHi:  .fill N, 0

rowLo: .fill 25, <(SCREEN + i*40)
rowHi: .fill 25, >(SCREEN + i*40)
