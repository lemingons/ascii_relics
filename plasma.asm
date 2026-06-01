// =====================================================================
//  PLASMA - falujace kolory (C64 / KickAssembler)
//
//  Ekran = pelne bloki ($A0); animujemy tylko COLOR RAM.
//  Trik "rozdzielonych sinusow": wartosc(x,y) = colWave[x] + rowWave[y].
//  Dzieki temu na klatke liczymy tylko 40+25 wartosci fal, a nie 1000.
//  Kazda fala to suma DWOCH sinusow o roznych czestotliwosciach, a cztery
//  fazy dryfuja z roznymi predkosciami -> organiczny, falujacy ruch.
//  Kolor = paleta[(colWave[x] + rowWave[y]) & $ff].
//  Tablice sinus i palety liczone przy kompilacji.
// =====================================================================

.const SCREEN = $0400
.const COLOR  = $d800
.const RASTER = $fc

// --- zero page ---
.const a    = $02               // biezaca faza A przy liczeniu colWave/rowWave
.const b    = $03               // biezaca faza B
.const rv   = $04               // rowWave[y] (stale w wierszu)
.const yTmp = $05               // zachowany licznik wiersza
.const tX1  = $06               // dryfujace fazy
.const tX2  = $07
.const tY1  = $08
.const tY2  = $09

// =====================================================================
*= $0801 "Basic Upstart"
BasicUpstart(start)

// kod od razu za upstartem -> brak 2KB dziury w pliku (ekran $0400-$07e7
// jest ponizej, wiec nie ma kolizji)
*= $0810 "Main Program"
start:
        sei
        lda #$00
        sta $d020
        sta $d021

        // wypelnij ekran pelnym blokiem ($A0)
        ldx #$00
fill:
        lda #$a0
        sta SCREEN+$000,x
        sta SCREEN+$100,x
        sta SCREEN+$200,x
        sta SCREEN+$2e8,x
        inx
        bne fill

        lda #$00
        sta tX1
        sta tX2
        sta tY1
        sta tY2

// =====================================================================
//  PETLA GLOWNA
// =====================================================================
frame:
wait:
        lda $d012
        cmp #RASTER
        bne wait

        // --- policz colWave[0..39] = sin[x*4+tX1] + sin[x*7+tX2] ---
        lda tX1
        sta a
        lda tX2
        sta b
        ldx #$00
cwLoop:
        ldy a
        lda sintab,y
        ldy b
        clc
        adc sintab,y
        sta colWave,x
        lda a
        clc
        adc #4
        sta a
        lda b
        clc
        adc #7
        sta b
        inx
        cpx #40
        bne cwLoop

        // --- policz rowWave[0..24] = sin[y*6+tY1] + sin[y*3+tY2] ---
        lda tY1
        sta a
        lda tY2
        sta b
        ldx #$00
rwLoop:
        ldy a
        lda sintab,y
        ldy b
        clc
        adc sintab,y
        sta rowWave,x
        lda a
        clc
        adc #6
        sta a
        lda b
        clc
        adc #3
        sta b
        inx
        cpx #25
        bne rwLoop

        // --- renderuj color RAM: kolor = paleta[colWave[x]+rowWave[y]] ---
        ldy #$00
rowLoop:
        lda rowWave,y
        sta rv
        lda colorRowLo,y
        sta storeCol+1
        lda colorRowHi,y
        sta storeCol+2
        sty yTmp
        ldx #$00
colLoop:
        lda colWave,x
        clc
        adc rv
        tay
        lda colorLUT,y
storeCol:
        sta $d800,x             // baza patchowana na COLOR + y*40
        inx
        cpx #40
        bne colLoop
        ldy yTmp
        iny
        cpy #25
        bne rowLoop

        // --- dryf faz (rozne predkosci) ---
        inc tX1
        lda tX2
        clc
        adc #2
        sta tX2
        lda tY1
        clc
        adc #3
        sta tY1
        inc tY2

        jmp frame

// =====================================================================
//  TABLICE (czas kompilacji)
// =====================================================================

// sinus 0..63
sintab:
        .fill 256, round(31.5 + 31.5 * sin(i*2*PI/256))

// paleta cykliczna (symetryczna -> plynne zawijanie):
// niebieski -> jasnoniebieski -> cyjan -> jasnoszary -> bialy -> ... -> z powrotem
.var pal = List().add($06,$06,$0e,$0e,$03,$03,$0f,$0f,$01,$01,$0f,$0f,$03,$03,$0e,$0e)
colorLUT:
        .fill 256, pal.get(floor(i/16))

// adresy poczatkow wierszy color RAM
colorRowLo: .fill 25, <(COLOR + i*40)
colorRowHi: .fill 25, >(COLOR + i*40)

// bufory fal
colWave: .fill 40, 0
rowWave: .fill 25, 0
