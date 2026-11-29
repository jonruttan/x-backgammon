; # x-backgammon -- backgammon on x-lang
;
; ## backgammon/match.x -- a match: its length, the score, the Crawford game
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; A match is played to LENGTH points; the first side to reach it wins.
; The game after the one in which a side first comes within a point of
; LENGTH, the other side not, is the Crawford game, played without the
; cube; the games after it are post-Crawford.  The score counts the
; points each game was won by, past LENGTH when the last game takes a
; side there.
;
; A match is a Vector: its length, the score (WHITE . BLACK), and whether
; the Crawford game has been played.

(module backgammon/match)

(import x/type/vector)
(import x/core/doors int+ int- int* int/ int< int= io-display-to-str)
(import backgammon/board WHITE BLACK)
(import backgammon/met met-equity met-post-crawford)
(import backgammon/game game-new game-match game-set-match! game-crawford? game-turn game-cube)

(def match-make (fn (_ n) (Vector of n (pair 0 0) #f)))

(def match-length (fn (_ m) (Vector ref 0 m)))
(def match-score (fn (_ m) (Vector ref 1 m)))

(def %points (fn (_ s side) (if (int= side WHITE) (first s) (rest s))))

; The side that has won M, or ().
(def match-winner
  (fn (_ m)
    (def s (match-score m))
    (match ((not (int< (first s) (match-length m))) WHITE)
           ((not (int< (rest s) (match-length m))) BLACK)
           (#t ()))))

; Where the next game of M stands to the Crawford game: post once it has
; been played, crawford when one side alone is a point from the length,
; else pre.
(def %standing
  (fn (_ m)
    (def one (fn (_ side) (int= (%points (match-score m) side) (int- (match-length m) 1))))
    (match ((Vector ref 2 m) (lit post))
           ((if (one WHITE) (not (one BLACK)) (one BLACK)) (lit crawford))
           (#t (lit pre)))))

; The match game G is a game of, as its score stood when G began: for a
; game read from a position, the match it continues.  () for money.
(def match-of-game
  (fn (_ g)
    ((fn (_ m) (if (null? m) () (Vector of (first m) (pair (List ref 1 m) (List ref 2 m)) (eq? (List ref 3 m) (lit post)))))
     (game-match g))))

; The next game of M, its dice from RND.
(def match-game
  (fn (_ m rnd)
    (def s (match-score m))
    (game-set-match! (game-new rnd) (list (match-length m) (first s) (rest s) (%standing m)))))

; The result R of G, (WINNER POINTS KIND), counted in M by SIGN: 1 to
; count it, -1 to take it back.
(def match-count!
  (fn (_ m g r sign)
    (def s (match-score m))
    (def n (int* sign (first (rest r))))
    (Vector set! 1 (if (int= (first r) WHITE) (pair (int+ (first s) n) (rest s)) (pair (first s) (int+ (rest s) n))) m)
    (when (game-crawford? g) (Vector set! 2 (int= sign 1) m))
    m))

(def %name (fn (_ side) (if (int= side WHITE) "White" "Black")))

; The score of M as the board says it, "White 2, Black 1, to 5", with
; ", Crawford" when CRAWFORD, for the Crawford game.
(def match-text
  (fn (_ m crawford)
    (def s (match-score m))
    (Str8 append "White " (io-display-to-str (first s)) ", Black " (io-display-to-str (rest s))
      ", to " (io-display-to-str (match-length m)) (if crawford ", Crawford" ""))))

; Who won M and by what, "White wins the match, 5 to 3"; "" while it is on.
(def match-won-text
  (fn (_ m)
    (def w (match-winner m))
    (if (null? w) ""
      (Str8 append (%name w) " wins the match, " (io-display-to-str (%points (match-score m) w))
        " to " (io-display-to-str (%points (match-score m) (int- 1 w)))))))

; --- the chance of winning the match ------------------------------------------------
;
; From backgammon/met, in millionths, by the points each side needs:
; before the Crawford game the table's chances, a side a point away in
; its row 1, the Crawford game's; after it the post-Crawford row.

; SIDE's chance of winning G's match, once WINNER has won POINTS more in
; G.
(def match-chance
  (fn (_ g side winner points)
    (def m (game-match g))
    (def n (first m))
    (def away (fn (_ s) (int- n (int+ (List ref (if (int= s WHITE) 1 2) m) (if (int= s winner) points 0)))))
    (def me (away side))
    (def opp (away (int- 1 side)))
    (def after (not (eq? (List ref 3 m) (lit pre))))
    (match ((int< me 1) 1000000)
           ((int< opp 1) 0)
           ((if after (int= me 1) #f) (int- 1000000 (met-post-crawford opp)))
           ((if after (int= opp 1) #f) (met-post-crawford me))
           (#t (met-equity me opp)))))

; The chance, in millionths, a side doubled needs to take, the cube dead
; and no gammons: its chance after passing, PASS, less after losing the
; doubled game, LOSE, over winning it, WIN, less LOSE.  0 when the game
; doubled is worth no more either way.  For money, the points -1, -2 and
; 2, it is 250000.
(def take-point
  (fn (_ pass lose win)
    ; in thousandths first, the product kept within 31 bits
    (if (int< lose win) (int* 1000 (int/ (int* (int- pass lose) 1000) (int- win lose))) 0)))

(def MONEY-TAKE-POINT (take-point -1 -2 2))

; In G's match, the take point of the side the side to move doubles.
(def match-take-point
  (fn (_ g)
    (def d (game-turn g))
    (def t (int- 1 d))
    (def c (game-cube g))
    (take-point (match-chance g t d c) (match-chance g t d (int* 2 c)) (match-chance g t t (int* 2 c)))))

(provide backgammon/match
  match-make match-of-game match-length match-score match-winner match-game match-count! match-text match-won-text
  match-chance take-point MONEY-TAKE-POINT match-take-point)
