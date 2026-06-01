// =====================================================================
//  FATUM - proste intro na C64 (KickAssembler)
//  - mały delay na starcie
//  - animowane czyszczenie ekranu kropkami (wipe in / wipe out)
//  - logo "FATUM" z bloczkow PETSCII + cien + gradient kolorow
//  - plynny hardware scroll na dolnej linii ($d016), docyklowany
// =====================================================================

.const SCREEN       = $0400
.const COLOR        = $d800
.const SCROLL_ROW   = SCREEN + 24*40        // dolna linia ($07C0)
.const SCROLL_COL   = COLOR  + 24*40
.const LOGO_BASE    = SCREEN + 8*40 + 5     // logo: wiersz 8, kolumna 5

.const RASTER_LINE  = $fc                   // dolny border (pod wierszem 24)
.const DOTCHAR      = $51                    // pelne kolko (kropka)
.const SHADOW_COL   = $0b                    // ciemny szary - cien logo

// --- zmienne w zero page ---
.const ptr     = $f7                        // wskaznik roboczy ($f7/$f8)
.const tmpChar = $f9                        // znak do wypelnienia kolumny
.const col     = $fa                        // licznik kolumn (wipe)
.const xscr    = $fb                        // wartosc scrollu X (0..7)
.const msgPtr  = $fc                        // wskaznik tekstu ($fc/$fd)

// =====================================================================
*= $0801 "Basic Upstart"
BasicUpstart(start)

*= $1000 "Main Program"
start:
        sei

        // --- czarne tlo i ramka ---
        lda #$00
        sta $d020
        sta $d021

        // --- wstepne czyszczenie (spacja) + kolor bialy ---
        ldx #$00
clrloop:
        lda #$20
        sta SCREEN+$000,x
        sta SCREEN+$100,x
        sta SCREEN+$200,x
        sta SCREEN+$2e8,x
        lda #$02                // bialy
        sta COLOR+$000,x
        sta COLOR+$100,x
        sta COLOR+$200,x
        sta COLOR+$2e8,x
        inx
        bne clrloop

        // --- maly delay na starcie ---
        Delay(40)

        // --- WIPE IN: zalewamy ekran kropkami (2 kolumny / klatke) ---
        lda #$00
        sta col
wipeIn:
        ldx col
        lda #DOTCHAR
        jsr fillCol
        inc col
        ldx col
        lda #DOTCHAR
        jsr fillCol
        inc col
        jsr wait1frame
        lda col
        cmp #40
        bne wipeIn

        // --- chwila pauzy z pelnym ekranem kropek ---
        Delay(20)

        // --- WIPE OUT: scieramy kropki (2 kolumny / klatke) ---
        lda #$00
        sta col
wipeOut:
        ldx col
        lda #$20
        jsr fillCol
        inc col
        ldx col
        lda #$20
        jsr fillCol
        inc col
        jsr wait1frame
        lda col
        cmp #40
        bne wipeOut

        // --- kolor dolnej linii (scroll) na zolto ---
        ldx #$00
colloop:
        lda #$07                // zolty
        sta SCROLL_COL,x
        inx
        cpx #40
        bne colloop

        // --- najpierw CIEN (offset +1 wiersz, +1 kolumna) ---
        DrawBlocks(logoRow1, LOGO_BASE + 0*40 + 41, SHADOW_COL)
        DrawBlocks(logoRow2, LOGO_BASE + 1*40 + 41, SHADOW_COL)
        DrawBlocks(logoRow3, LOGO_BASE + 2*40 + 41, SHADOW_COL)
        DrawBlocks(logoRow4, LOGO_BASE + 3*40 + 41, SHADOW_COL)
        DrawBlocks(logoRow5, LOGO_BASE + 4*40 + 41, SHADOW_COL)

        // --- wlasciwe logo z gradientem kolorow ---
        DrawBlocks(logoRow1, LOGO_BASE + 0*40, $01)     // bialy
        DrawBlocks(logoRow2, LOGO_BASE + 1*40, $0f)     // jasny szary
        DrawBlocks(logoRow3, LOGO_BASE + 2*40, $0e)     // jasny niebieski
        DrawBlocks(logoRow4, LOGO_BASE + 3*40, $0e)     // jasny niebieski
        DrawBlocks(logoRow5, LOGO_BASE + 4*40, $06)     // niebieski

        // --- inicjalizacja scrolla ---
        lda #$07
        sta xscr
        lda #<message
        sta msgPtr
        lda #>message
        sta msgPtr+1

// =====================================================================
//  PETLA GLOWNA - plynny scroll, docyklowany do dolnego bordera
// =====================================================================
mainloop:
        // czekaj na raster PONIZEJ wiersza 24 (zeby nie ciac obrazu)
wait:
        lda $d012
        cmp #RASTER_LINE
        bne wait

        // przesun obraz w poziomie ($d016, dolne 3 bity = scroll X)
        // tryb 38 kolumn (bit3=0) zeby brzegi byly schowane
        dec xscr
        lda xscr
        and #$07
        sta xscr
        sta $d016

        // pelen cykl 8 pikseli -> przesun znaki o jeden w lewo
        cmp #$07
        bne mainloop

        // --- shift dolnej linii o 1 znak w lewo ---
        ldx #$00
shift:
        lda SCROLL_ROW+1,x
        sta SCROLL_ROW,x
        inx
        cpx #39
        bne shift

        // --- pobierz nowy znak z tekstu ---
        ldy #$00
        lda (msgPtr),y
        bne notend
        // koniec tekstu -> wroc na poczatek
        lda #<message
        sta msgPtr
        lda #>message
        sta msgPtr+1
        lda (msgPtr),y
notend:
        sta SCROLL_ROW+39       // wstaw znak po prawej (w borderze)

        // przesun wskaznik tekstu
        inc msgPtr
        bne mainloop
        inc msgPtr+1
        jmp mainloop

// =====================================================================
//  PODPROGRAMY
// =====================================================================

// fillCol: wypelnia cala kolumne ekranu.
//   wejscie: A = znak, X = numer kolumny (0..39)
//   niszczy: A, X, Y
fillCol:
        sta tmpChar
        txa
        clc
        adc #<SCREEN
        sta ptr
        lda #>SCREEN
        adc #$00
        sta ptr+1
        ldx #25                 // 25 wierszy
        ldy #$00
fc_loop:
        lda tmpChar
        sta (ptr),y
        lda ptr
        clc
        adc #40                 // nastepny wiersz
        sta ptr
        bcc fc_nc
        inc ptr+1
fc_nc:
        dex
        bne fc_loop
        rts

// wait1frame: czeka na pelna klatke (przejscie przez RASTER_LINE)
wait1frame:
!:      lda $d012
        cmp #RASTER_LINE
        beq !-                  // jesli jestesmy na linii, poczekaj az minie
!:      lda $d012
        cmp #RASTER_LINE
        bne !-                  // a teraz poczekaj az do niej dojdzie
        rts

// =====================================================================
//  MAKRA
// =====================================================================

// Delay: czeka 'frames' klatek
.macro Delay(frames) {
        ldx #frames
!:      jsr wait1frame
        dex
        bne !-
}

// DrawBlocks: rysuje bloczki ('*') z wiersza logo w danym kolorze.
//   spacje pomija (tlo jest juz czyste), wiec mozna nakladac warstwy.
.macro DrawBlocks(src, dst, color) {
        ldx #$00
!lp:    lda src,x
        cmp #42                 // '*'
        bne !sk+
        lda #$a0                // pelny (odwrocony) blok
        sta dst,x
        lda #color
        sta dst + $d400, x      // COLOR-SCREEN = $d400
!sk:    inx
        cpx #29
        bne !lp-
}

// =====================================================================
//  DANE: logo FATUM (29 znakow szerokosci, '*' = blok, ' ' = pusto)
// =====================================================================
.var sp = " "
.var F1="*****"
.var F2="*    "
.var F3="**** "
.var F4="*    "
.var F5="*    "
.var A1=" *** "
.var A2="*   *"
.var A3="*****"
.var A4="*   *"
.var A5="*   *"
.var T1="*****"
.var T2="  *  "
.var T3="  *  "
.var T4="  *  "
.var T5="  *  "
.var U1="*   *"
.var U2="*   *"
.var U3="*   *"
.var U4="*   *"
.var U5=" *** "
.var M1="*   *"
.var M2="** **"
.var M3="* * *"
.var M4="*   *"
.var M5="*   *"

logoRow1: .text F1+sp+A1+sp+T1+sp+U1+sp+M1
logoRow2: .text F2+sp+A2+sp+T2+sp+U2+sp+M2
logoRow3: .text F3+sp+A3+sp+T3+sp+U3+sp+M3
logoRow4: .text F4+sp+A4+sp+T4+sp+U4+sp+M4
logoRow5: .text F5+sp+A5+sp+T5+sp+U5+sp+M5

// =====================================================================
//  TEKST SCROLLA (kody ekranu, bez znaku '@' = 0!)
// =====================================================================
.encoding "screencode_upper"
message:
        .text "FATUM PRESENTS ... A SIMPLE INTRO CODED IN KICKASSEMBLER ON LINUX ANNO 2026 ...   "
        .text "GREETINGS TO ALL C64 SCENERS OUT THERE !   "
        .text "ENJOY THE SMOOTH HARDWARE SCROLL AND THE BLOCKY LOGO WITH SHADOWS ...      "
        .text "WRAPPING AROUND NOW ...        "
        .byte 0
