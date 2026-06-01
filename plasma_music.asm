// =====================================================================
//  PLASMA + MUSIC - 4K intro (C64 / KickAssembler)
//
//  Plazma (jak plasma.asm, odchudzona) + muzyka SID grana z IRQ.
//  Ukladanka na 4K:
//   - muzyka spakowana w pliku TUZ za kodem i kopiowana do $1000 przy
//     starcie (brak dziury/paddingu w pliku)
//   - plazma: 16-bajtowa paleta + >>4 zamiast 256B LUT; bufory fal w RAM
//   - muzyka z przerwania rastrowego = stale 50 Hz, niezaleznie od plazmy
// =====================================================================

.const COLOR = $d800

.var music = LoadSid("Insidious_Pleasures.sid")
.var MPAGES = floor((music.size + 255) / 256)   // strony do skopiowania

// --- zero page ---
.const a    = $02               // (i src przy kopiowaniu)
.const b    = $03
.const dstP = $04               // ($04/$05) cel kopiowania
.const rv   = $04               // (po kopiowaniu reuse) rowWave[y]
.const yTmp = $05
.const cptr = $06               // ($06/$07) wskaznik color RAM (wiersz)
.const tX1  = $08
.const tX2  = $09
.const tY1  = $0a
.const tY2  = $0b

// bufory fal w wolnym RAM (nie zajmuja pliku)
.const colWave = $0340          // 40 bajtow
.const rowWave = $0368          // 25 bajtow

// =====================================================================
*= $0801 "Basic Upstart"
BasicUpstart(start)

*= $080d "Main"
start:
        sei
        lda #$00
        sta $d020
        sta $d021

        // ekran = pelne bloki
        ldx #$00
fill:
        lda #$a0
        sta $0400,x
        sta $0500,x
        sta $0600,x
        sta $06e8,x
        inx
        bne fill

        // --- skopiuj muzyke z pliku (musicData) do $1000 ---
        // zakresy zrodlo/cel nachodza sie -> kopiuj OD GORY w dol
        // (offset cel-zrodlo > 1 strona, wiec strona-po-stronie jest OK)
        lda #<musicData
        sta a
        lda #>musicData
        clc
        adc #[MPAGES-1]
        sta a+1
        lda #<music.location
        sta dstP
        lda #>music.location
        clc
        adc #[MPAGES-1]
        sta dstP+1
        ldx #MPAGES
        ldy #$00
copy:
        lda (a),y
        sta (dstP),y
        iny
        bne copy
        dec a+1
        dec dstP+1
        dex
        bne copy

        // --- init muzyki ---
        lda #$00
        jsr music.init

        // --- zegary fazy ---
        lda #$00
        sta tX1
        sta tX2
        sta tY1
        sta tY2

        // --- raster IRQ do grania muzyki (stale 50 Hz) ---
        lda #$7f
        sta $dc0d               // wylacz IRQ CIA1
        lda $dc0d               // skasuj zaleglosci
        lda #$01
        sta $d01a               // wlacz zrodlo IRQ rastra
        lda #$1b
        sta $d011               // bit8 rastra = 0, ekran on
        lda #$fc
        sta $d012               // linia przerwania
        lda #<irq
        sta $0314
        lda #>irq
        sta $0315
        cli

// =====================================================================
//  PETLA GLOWNA - plazma (sama sie throttluje czasem renderu ~35 fps)
// =====================================================================
frame:
        // colWave[0..39] = sin[x*4+tX1] + sin[x*7+tX2]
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

        // rowWave[0..24] = sin[y*6+tY1] + sin[y*3+tY2]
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

        // render color RAM: kolor = pal[(colWave[x]+rowWave[y])>>4]
        lda #<COLOR
        sta cptr
        lda #>COLOR
        sta cptr+1
        ldy #$00
rowLoop:
        lda rowWave,y
        sta rv
        lda cptr
        sta storeCol+1
        lda cptr+1
        sta storeCol+2
        sty yTmp
        ldx #$00
colLoop:
        lda colWave,x
        clc
        adc rv
        lsr
        lsr
        lsr
        lsr
        tay
        lda pal,y
storeCol:
        sta $d800,x             // baza patchowana na COLOR + y*40
        inx
        cpx #40
        bne colLoop
        // cptr += 40
        lda cptr
        clc
        adc #40
        sta cptr
        bcc noHi
        inc cptr+1
noHi:
        ldy yTmp
        iny
        cpy #25
        bne rowLoop

        // dryf faz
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
//  IRQ - gra muzyke raz na klatke i wraca przez KERNAL
// =====================================================================
irq:
        lda $d019
        sta $d019               // ack raster
        jsr music.play
        jmp $ea81               // KERNAL: przywroc rejestry + RTI

// =====================================================================
//  TABLICE + spakowana muzyka
// =====================================================================
sintab:
        .fill 256, round(31.5 + 31.5 * sin(i*2*PI/256))

// paleta cykliczna (symetryczna -> plynne zawijanie)
pal:
        .byte $06,$06,$0e,$0e,$03,$03,$0f,$0f,$01,$01,$0f,$0f,$03,$03,$0e,$0e

// dane SID spakowane tutaj; kopiowane do $1000 przy starcie
musicData:
        .fill music.size, music.getData(i)
