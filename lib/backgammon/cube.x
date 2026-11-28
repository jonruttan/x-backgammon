; # x-backgammon -- backgammon on x-lang
;
; ## backgammon/cube.x -- the engine's cube: when it doubles, when it takes
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; The engine handles the cube in a race, where the sides have passed
; each other, and leaves it alone while they still meet: in contact it
; never doubles and always takes.
;
; When both sides have only their home boards left and the bear-off
; table (backgammon/bearoff) holds them, the chance the side to roll
; wins is known: it doubles from 68%, or from just over even when the
; other side is sure to be off in its next roll, and a double is taken
; while the taker keeps 22%, 25% when the doubler is sure to be off.
;
; A longer race is judged by the Keith count: each side's pips, and 2
; for each checker past the first on its 1-point, 1 for each past the
; first on its 2-point, 1 for each past the third on its 3-point, and 1
; for each of its 4-, 5- and 6-points empty.  The side to roll adds a
; seventh to its count.  It doubles when that exceeds the other's count
; by 4 or less, redoubles by 3 or less, and a double is taken when it
; exceeds the other's by 2 or more.
;
; Those are the thresholds for money.  In a match they move by how far
; the take point at the score, worked from the match equity table, is
; from money's 25%.  A side never doubles when winning the game at the
; cube's value already wins it the match; after the Crawford game the
; side behind doubles at once; and on the last roll of a bear-off a side
; doubles when the doubled game raises its chance of the match.

(module backgammon/cube)

(import backgammon/board WHITE pos-me pos-opp pos-me-pips pos-opp-pips)
(import backgammon/eval eval-contact? eval-home)
(import backgammon/bearoff BEAROFF-ONE bearoff-table bearoff-max bearoff-rank bearoff-win bearoff-chance)
(import backgammon/game game-pos game-turn game-owner game-cube game-match)
(import backgammon/match match-chance match-take-point MONEY-TAKE-POINT)
(import x/core/doors int+ int- int* int/ int< int=)

; The checkers past N on a point holding C.
(def %past (fn (_ c n) (if (int< n c) (int- c n) 0)))

; The Keith count of the side COUNT reads, PIPS its pips.
(def %keith
  (fn (_ count pips)
    (int+ pips
      (int+ (int* 2 (%past (count 0) 1))
        (int+ (%past (count 1) 1)
          (int+ (%past (count 2) 3)
            (int+ (if (int= (count 3) 0) 1 0) (int+ (if (int= (count 4) 0) 1 0) (if (int= (count 5) 0) 1 0)))))))))

; Eight times the side to roll's count, a seventh added, less seven
; times the other's: 7 times by how much the first exceeds the second.
(def %keith-lead
  (fn (_ p)
    (int- (int* 8 (%keith (fn (_ i) (pos-me p i)) (pos-me-pips p)))
          (int* 7 (%keith (fn (_ j) (pos-opp p j)) (pos-opp-pips p))))))

; The table, when it holds both sides of P: both home, neither with more
; checkers than it was solved for.  () otherwise.
(def %table-for
  (fn (_ p)
    ((fn (_ t mine theirs)
       (if (null? t) ()
         (if (if (int< mine 0) #t (if (int< theirs 0) #t (if (int< (bearoff-max t) mine) #t (int< (bearoff-max t) theirs)))) ()
           t)))
     (bearoff-table) (eval-home (fn (_ i) (pos-me p i))) (eval-home (fn (_ j) (pos-opp p j))))))

(def %rank-me (fn (_ t p) (bearoff-rank t (fn (_ i) (pos-me p i)))))
(def %rank-opp (fn (_ t p) (bearoff-rank t (fn (_ j) (pos-opp p j)))))

; #t when the side COUNT reads is sure to be off in its next roll.
(def %sure? (fn (_ t r) (int= (bearoff-chance t r 1) BEAROFF-ONE)))

; --- the thresholds -----------------------------------------------------------------
;
; For money, as percentages and in the Keith count's sevenths of a pip.

(def DOUBLE-AT 68)
(def TAKE-AT 22)
(def SURE-TAKE-AT 25)
(def KEITH-DOUBLE 28)
(def KEITH-REDOUBLE 21)
(def KEITH-TAKE 14)

; In a match the thresholds move with the score: by SHIFT, how far the
; take point at the score, from backgammon/match, is from money's, in
; millionths.  A Keith margin moves at the rate the money thresholds
; give: the points between the double and the pass (100 less TAKE-AT,
; less DOUBLE-AT) span the sevenths between KEITH-DOUBLE and KEITH-TAKE.
(def %shift (fn (_ g) (if (null? (game-match g)) 0 (int- (match-take-point g) MONEY-TAKE-POINT))))

; SHIFT, in millionths, in BEAROFF-ONE units: BEAROFF-ONE is 2^20, and
; 2^20 / 10^6 is 1024 / 15625 after 1 / 16 is taken out.
(def %in-table (fn (_ shift) (int/ (int* (int/ shift 16) 1024) 15625)))

(def %in-keith
  (fn (_ shift) (int/ (int* (int/ shift 100) (int- KEITH-DOUBLE KEITH-TAKE)) (int* (int- (int- 100 TAKE-AT) DOUBLE-AT) 100))))

(def %percent (fn (_ n) (int/ (int* n BEAROFF-ONE) 100)))

; --- a match's own choices -----------------------------------------------------------

; #t when doubling raises nothing: the side to move in G, winning the
; game at the cube's value, would already win the match.
(def %dead?
  (fn (_ g)
    (def d (game-turn g))
    (not (int< (match-chance g d d (game-cube g)) (match-chance g d d (int* 2 (game-cube g)))))))

; #t after the Crawford game when the side to move in G trails, the
; other a point from the match.
(def %trailing?
  (fn (_ g)
    (def m (game-match g))
    (if (eq? (List ref 3 m) (lit post))
      ((fn (_ me opp) (if (int= (int- (first m) opp) 1) (not (int= (int- (first m) me) 1)) #f))
       (List ref (if (int= (game-turn g) WHITE) 1 2) m) (List ref (if (int= (game-turn g) WHITE) 2 1) m))
      #f)))

; The last roll in a match, the other side sure to be off next: doubling
; when the doubled game raises the side to move's chance of the match,
; WIN its chance of the game in BEAROFF-ONE units.  A pass leaves it no
; worse than not doubling, so it is the doubled game against the cube as
; it is: WIN times what a doubled win adds against the rest times what a
; doubled loss takes, in thousandths to keep within 31 bits.
(def %last-double?
  (fn (_ g win)
    (def d (game-turn g))
    (def o (int- 1 d))
    (def c (game-cube g))
    (def p (int/ (int* win 1000) BEAROFF-ONE))
    (int< (int* (int- 1000 p) (int/ (int- (match-chance g d o c) (match-chance g d o (int* 2 c))) 1000))
          (int* p (int/ (int- (match-chance g d d (int* 2 c)) (match-chance g d d c)) 1000)))))

; Whether the side to move in G, still to roll, doubles.
(def cube-double?
  (fn (_ g)
    (def p (game-pos g))
    (def t (%table-for p))
    (def in-match (not (null? (game-match g))))
    (def shift (%shift g))
    (match
      ((if in-match (%dead? g) #f) #f)
      ((if in-match (%trailing? g) #f) #t)
      ((eval-contact? p) #f)
      ((null? t)
        (not (int< (int+ (if (null? (game-owner g)) KEITH-DOUBLE KEITH-REDOUBLE) (%in-keith shift)) (%keith-lead p))))
      (#t ((fn (_ win last)
             (match (last (if in-match (%last-double? g win) (int< (int/ BEAROFF-ONE 2) win)))
                    (#t (not (int< win (int- (%percent DOUBLE-AT) (%in-table shift)))))))
           (bearoff-win t (%rank-me t p) (%rank-opp t p)) (%sure? t (%rank-opp t p)))))))

; Whether the other side takes the double of the side to move in G.
(def cube-take?
  (fn (_ g)
    (def p (game-pos g))
    (def t (%table-for p))
    (def shift (%shift g))
    (match
      ((eval-contact? p) #t)
      ((null? t) (not (int< (%keith-lead p) (int+ KEITH-TAKE (%in-keith shift)))))
      (#t ((fn (_ keep sure)
             (not (int< keep (int+ (%percent (if sure SURE-TAKE-AT TAKE-AT)) (%in-table shift)))))
           (int- BEAROFF-ONE (bearoff-win t (%rank-me t p) (%rank-opp t p))) (%sure? t (%rank-me t p)))))))

(provide backgammon/cube cube-double? cube-take?)
