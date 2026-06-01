// =====================================================================
//  TUNEL WEKTOROWY v3 - pęd w głąb (C64 / KickAssembler)
//
//  Mocna perspektywa: pierscienie przyspieszaja na widza (radius=FOCAL/z).
//  Gasna do czerni i sa KASOWANE zanim uросna poza ekran -> wspolrzedne
//  zostaja na ekranie (bez przycinania linii), a efekt to pęd w tunel.
//  Laczniki wzdluzne = sciany tuby zbiegajace sie do srodka.
//  Glebia monotoniczna (posortowane) -> czyste laczniki, bezszwowa petla.
//
//  Runtime = rysowanie linii; double buffering (silnik z starfield2).
// =====================================================================

.const COLOR   = $d800
.const RASTER  = $fc
.const DOTCHAR = $51

.const CX = 20
.const CY = 12

.var STEPS  = 10                // mniej klatek = szybszy pęd (tempo ~ STEPS)
.var NRINGS = 11
.var M      = 8
.var z0     = 1.0
.var ZSTEP  = 1.3
.var FOCAL  = 26.0
.var YASP   = 0.55
.var TURNS  = 0.25              // obrot na petle (wielokrotnosc 1/M = bezszwowo)

// --- zero page ---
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
.const step    = $15
.const vxBase  = $16
.const vyBase  = $18
.const cBase   = $1a
.const rr      = $1c
.const mm      = $1d
.const baseIdx = $1e

// bufory wierzcholkow/kolorow biezacej klatki (wolny RAM $c000)
.const vxAll = $c000            // NRINGS*M = 88
.const vyAll = $c060            // 88
.const colAll= $c0c0            // NRINGS = 11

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
        sta step

// =====================================================================
//  PETLA GLOWNA
// =====================================================================
frame:
        jsr clearBuf

        ldx step
        lda frameOffLo,x
        clc
        adc #<vxTab
        sta vxBase
        lda frameOffHi,x
        adc #>vxTab
        sta vxBase+1
        lda frameOffLo,x
        clc
        adc #<vyTab
        sta vyBase
        lda frameOffHi,x
        adc #>vyTab
        sta vyBase+1
        lda cOffLo,x
        clc
        adc #<colTab
        sta cBase
        lda cOffHi,x
        adc #>colTab
        sta cBase+1

        // wczytaj wszystkie wierzcholki (NRINGS*M) i kolory (NRINGS)
        ldy #$00
cpv:
        lda (vxBase),y
        sta vxAll,y
        lda (vyBase),y
        sta vyAll,y
        iny
        cpy #[NRINGS*M]
        bne cpv
        ldy #$00
cpc:
        lda (cBase),y
        sta colAll,y
        iny
        cpy #NRINGS
        bne cpc

        // --- krawedzie pierscieni (pomijamy czarne = skasowane) ---
        lda #$00
        sta rr
reRing:
        ldx rr
        lda colAll,x
        beq reNext              // czarny -> pomin
        sta col
        txa
        asl
        asl
        asl
        sta baseIdx
        lda #$00
        sta mm
reM:
        lda baseIdx
        clc
        adc mm
        tax
        lda vxAll,x
        sta x0
        lda vyAll,x
        sta y0
        lda mm
        clc
        adc #$01
        and #$07
        clc
        adc baseIdx
        tax
        lda vxAll,x
        sta x1
        lda vyAll,x
        sta y1
        jsr drawLine
        inc mm
        lda mm
        cmp #M
        bne reM
reNext:
        inc rr
        lda rr
        cmp #NRINGS
        bne reRing

        // --- laczniki rr->rr+1 (tylko gdy oba pierscienie widoczne) ---
        lda #$00
        sta rr
coRing:
        ldx rr
        lda colAll,x
        beq coNext              // rr czarny
        inx
        lda colAll,x
        beq coNext              // rr+1 czarny
        ldx rr
        lda colAll,x
        sta col
        txa
        asl
        asl
        asl
        sta baseIdx
        lda #$00
        sta mm
coM:
        lda baseIdx
        clc
        adc mm
        tax
        lda vxAll,x
        sta x0
        lda vyAll,x
        sta y0
        lda baseIdx
        clc
        adc #$08
        adc mm
        tax
        lda vxAll,x
        sta x1
        lda vyAll,x
        sta y1
        jsr drawLine
        inc mm
        lda mm
        cmp #M
        bne coM
coNext:
        inc rr
        lda rr
        cmp #[NRINGS-1]
        bne coRing

        // --- flip na pustym rastrze ---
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

        inc step
        lda step
        cmp #STEPS
        beq stepWrap
        jmp frame
stepWrap:
        lda #$00
        sta step
        jmp frame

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
//  drawLine - linia (x0,y0)-(x1,y1), znak DOTCHAR, kolor 'col'
//             (wszystkie wspolrzedne 0..39/0..24 - czarne pierscienie kasowane)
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
//  plotCell - DOTCHAR/col w (x0,y0) do aktywnego bufora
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
        lda #DOTCHAR
        sta (sp),y
        lda col
        sta (cpl),y
        rts

// =====================================================================
//  TABLICE (czas kompilacji)
// =====================================================================
// glebia monotoniczna: i=0 najblizej, rosnie z i; przeplyw przez s
.function ringZ(s, i) {
        .return z0 + (i + 1 - s/STEPS) * ZSTEP
}
// kolor wg promienia ekranowego r=FOCAL/z: czern->jasniej->bialy->...->czern
// (czern na obu koncach => recykling/kasowanie bez 'popa')
.function depthCol(zz) {
        .var r = FOCAL / zz
        .var c = $00
        .if (r >= 2)  { .eval c = $06 }   // niebieski (daleko)
        .if (r >= 4)  { .eval c = $0e }   // jasnoniebieski
        .if (r >= 6)  { .eval c = $03 }   // cyjan
        .if (r >= 8)  { .eval c = $01 }   // bialy (usta tunelu)
        .if (r >= 12) { .eval c = $03 }   // cyjan
        .if (r >= 15) { .eval c = $06 }   // niebieski (blisko krawedzi)
        .if (r >= 18) { .eval c = $00 }   // za duzo -> kasuj (czern)
        .return c
}

vxTab:
        .for (var s=0; s<STEPS; s++) {
            .for (var i=0; i<NRINGS; i++) {
                .var r = FOCAL / ringZ(s,i)
                .var rot = s/STEPS * TURNS * 2 * PI
                .for (var m=0; m<M; m++) {
                    .byte round(CX + r * cos(m*2*PI/M + rot))
                }
            }
        }
vyTab:
        .for (var s=0; s<STEPS; s++) {
            .for (var i=0; i<NRINGS; i++) {
                .var r = FOCAL / ringZ(s,i)
                .var rot = s/STEPS * TURNS * 2 * PI
                .for (var m=0; m<M; m++) {
                    .byte round(CY - r*YASP * sin(m*2*PI/M + rot))
                }
            }
        }
colTab:
        .for (var s=0; s<STEPS; s++) {
            .for (var i=0; i<NRINGS; i++) {
                .byte depthCol(ringZ(s,i))
            }
        }

frameOffLo: .fill STEPS, <(i*NRINGS*M)
frameOffHi: .fill STEPS, >(i*NRINGS*M)
cOffLo:     .fill STEPS, <(i*NRINGS)
cOffHi:     .fill STEPS, >(i*NRINGS)

rowLo: .fill 25, <($0400 + i*40)
rowHi: .fill 25, >($0400 + i*40)
