# A match
# @weight 2

A match is played to a number of points.  The game after a side first
comes within a point of it is the Crawford game, without the cube; the
cube's choices move with the score, by the take point the match equity
table gives.


## the score

### a match's games carry the score, and the Crawford game follows a side's coming a point away

```backgammon
(def mt-m (match-make 5))
(def mt-g1 (match-game mt-m (Random sw 1)))
(def mt-m1 (game-match mt-g1))
(match-count! mt-m mt-g1 (list WHITE 4 2) 1)
(def mt-g2 (match-game mt-m (Random sw 1)))
(def mt-c (list (game-match mt-g2) (game-crawford? mt-g2) (game-may-double? mt-g2 WHITE) (game-may-double? mt-g2 BLACK)))
(match-count! mt-m mt-g2 (list BLACK 2 2) 1)
(def mt-g3 (match-game mt-m (Random sw 1)))
(write (list mt-m1 mt-c (game-match mt-g3) (game-crawford? mt-g3) (match-text mt-m #f) (match-winner mt-m)))
```
---
    ((5 0 0 'pre) ((5 4 0 'crawford) #t #f #f) (5 4 2 'post) #f "White 4, Black 2, to 5" ())


### a result taken back in the Crawford game leaves it still to play

```backgammon
(def mt-m (match-make 3))
(match-count! mt-m (match-game mt-m (Random sw 1)) (list BLACK 2 1) 1)
(def mt-g (match-game mt-m (Random sw 1)))
(match-count! mt-m mt-g (list WHITE 1 1) 1)
(match-count! mt-m mt-g (list WHITE 1 1) -1)
(write (list (match-score mt-m) (List ref 3 (game-match (match-game mt-m (Random sw 1)))) (match-text mt-m #t)))
```
---
    ((0 . 2) 'crawford "White 0, Black 2, to 3, Crawford")


### a side reaching the length wins, its points counted past it

```backgammon
(def mt-m (match-make 3))
(match-count! mt-m (match-game mt-m (Random sw 1)) (list BLACK 2 1) 1)
(match-count! mt-m (match-game mt-m (Random sw 1)) (list BLACK 3 3) 1)
(write (list (match-winner mt-m) (match-score mt-m) (match-won-text mt-m)))
```
---
    (1 (0 . 5) "Black wins the match, 5 to 0")


### a one-point match has no Crawford game

```backgammon
(write (List ref 3 (game-match (match-game (match-make 1) (Random sw 1)))))
```
---
    'pre


## the take point

### money's take point, and the score's from the table

The take point is the chance after passing less the chance after losing
the doubled game, over the chance after winning it less the same.  At
5-away each, Kazaross-XG2 gives the taker 42.268% after a pass (5-away
to 4-away), 35.205% after losing at 2 (5-away to 3-away) and 64.795%
after winning at 2 (3-away to 5-away): 7.063 / 29.59, 23.87%.  At
2-away each a pass leaves the taker 2-away to the doubler's Crawford
game, 32.264%, and the doubled game is the match.  After the Crawford
game the leader doubled by the trailer 2-away is left 50% by a pass.

```backgammon
(def mt-tp
  (fn (_ n w b standing)
    (match-take-point (game-set-match! (game-at (pos-start) () (Random sw 1)) (list n w b standing)))))
(write (list MONEY-TAKE-POINT (mt-tp 5 0 0 'pre) (mt-tp 5 3 3 'pre) (mt-tp 5 3 4 'post)))
```
---
    (250000 238000 322000 500000)


## the cube at a score

### after the Crawford game the trailer doubles at once, and the leader never

```backgammon
(def mt-at (fn (_ w b) (game-set-match! (game-at (pos-start) () (Random sw 1)) (list 5 w b 'post))))
(write (list (game-turn (mt-at 1 4)) (cube-double? (mt-at 1 4)) (cube-double? (mt-at 4 1)) (cube-double? (mt-at 4 4))))
```
---
    (0 #t #f #f)


### a side whose game at the cube's value wins the match does not double

```backgammon
(def mt-me '((6 . 5) (5 . 5) (4 . 5)))
(def mt-race
  (fn (_ m cube)
    (game-set-cube! (game-set-match! (game-at (pos-make WHITE mt-me '((6 . 12) (5 . 1) (4 . 1) (2 . 1))) () (Random sw 1)) m)
      cube (if (= cube 1) () WHITE) #f)))
(write (list (cube-double? (game-at (pos-make WHITE mt-me '((6 . 12) (5 . 1) (4 . 1) (2 . 1))) () (Random sw 1)))
             (cube-double? (mt-race '(5 1 0 pre) 1))
             (cube-double? (mt-race '(5 3 0 pre) 2))
             (cube-double? (mt-race '(1 0 0 pre) 1))))
```
---
    (#t #t #f #f)


### the take moves with the score: taken for money, passed by a leader who needs half

```backgammon
(def mt-me '((6 . 5) (5 . 5) (4 . 5)))
(def mt-g (fn (_ m) ((fn (_ g) (if (null? m) g (game-set-match! g m))) (game-at (pos-make WHITE mt-me '((6 . 12) (5 . 1) (4 . 1) (2 . 1))) () (Random sw 1)))))
(write (list (cube-take? (mt-g ())) (cube-take? (mt-g '(5 0 0 pre))) (cube-take? (mt-g '(5 3 4 post)))))
```
---
    (#t #t #f)


## playing a match

### a line at a time the score is said before each game and after it

```backgammon
(def mt-s (spec-session-match () 3 'none 1))
(write (list (first mt-s) (spec-has? "White 0, Black 0, to 1.\n" (rest mt-s)) (spec-has? " wins the match, " (rest mt-s))))
```
---
    (0 #t #t)


### on the board the score is on the status line; a match won, n starts a new one

```backgammon
(def st (tui-make (Random sw 2) 'none (opponent-engine)))
(tui-match! st 1)
(def mt-start (spec-view st 'match))
((fn (self n) (when (if (tui-engine-to-move? st) (int< n 400) #f) (do (tui-auto-play! st) (Heap collect) (self (+ n 1))))) 0)
(def mt-over (list (tui-message st) (tui-score st)))
(tui-command! st "new")
(def s (Screen make 24 120))
(spec-draw! st s)
(write (list mt-start mt-over (tui-score st) (spec-has? "White 0, Black 0, to 1" (spec-rows s (list 16)))))
```
---
    ((1 . #f) ("Black wins a gammon, 2 points.  Black wins the match, 2 to 0.  n starts a new match." (0 . 2)) (0 . 0) #t)


### the lessons are for money; a money position leaves the match

```backgammon
(def st (tui-make (Random sw 1) 'white (opponent-engine)))
(tui-match! st 3)
(tui-command! st "tutorial")
(def mt-t (tui-message st))
(tui-command! st "xgid XGID=-b----E-C---eE---c-e----B-:0:0:1:00:0:0:0:0:6")
(write (list mt-t (tui-message st) (tui-match st) (tui-score st)))
```
---
    ("The lessons are played for money, not in a match." "The position is set." () (0 . 0))


## positions and records

### an XGID carries the length, the scores, white's first, and the Crawford game

The scores are white's then black's, and the rules field is 1 in the
Crawford game, as GNU Backgammon's SetXGID reads them; a side a point
away outside the Crawford game is after it.

```backgammon
(def mt-x (fn (_ tail) (xgid-game (Str8 append "-b----E-C---eE---c-e----B-:0:0:1:" tail) (Random sw 1))))
(def mt-c (mt-x "31:4:2:1:5:6"))
(def mt-p (mt-x "31:4:2:0:5:6"))
(write (list (game-match mt-c) (xgid-text mt-c) (game-match mt-p) (xgid-text mt-p) (game-match (mt-x "31:1:3:0:7:6"))
             (pair? (game-dice (mt-x "00:4:2:1:5:6")))))
```
---
    ((5 4 2 'crawford) "XGID=-b----E-C---eE---c-e----B-:0:0:1:31:4:2:1:5:6" (5 4 2 'post) "XGID=-b----E-C---eE---c-e----B-:0:0:1:31:4:2:0:5:6" (7 1 3 'pre) #t)


### what cannot be a match's position says why

```backgammon
(write (List map (fn (_ id) (xgid-game id (Random sw 1)))
  (list "-b----E-C---eE---c-e----B-:0:0:1:31:5:2:0:5:6" "-b----E-C---eE---c-e----B-:0:0:1:31:4:2:2:5:6"
        "-b----E-C---eE---c-e----B-:0:0:1:31:3:2:1:5:6" "-b----E-C---eE---c-e----B-:1:1:1:31:4:2:1:5:6"
        "-b----E-C---eE---c-e----B-:0:0:1:D:4:2:1:5:6")))
```
---
    ("a score is a number of points below the match length" "in a match the rules are 1 for the Crawford game, else 0" "the Crawford game has one side alone a point from the match" "the cube stays in the middle at 1 in the Crawford game" "no double is offered in the Crawford game")


### a match's position plays on in that match, on the board and a line at a time

```backgammon
(def st (tui-make (Random sw 1) 'white (opponent-engine)))
(tui-command! st "xgid -b----E-C---eE---c-e----B-:0:0:1:31:4:2:1:5:6")
(def s (Screen make 24 120))
(spec-draw! st s)
(def mt-r (spec-session '("xgid -b----E-C---eE---c-e----B-:0:0:1:31:4:2:1:5:6" "quit") 7 'white))
(write (list (match-length (tui-match st)) (tui-score st) (spec-has? "White 4, Black 2, to 5, Crawford" (spec-rows s (list 16)))
             (spec-has? "White 4, Black 2, to 5, Crawford.\n" (rest mt-r))))
```
---
    (5 (4 . 2) #t #t)


### a match's .mat file gives its length and each game's score

```backgammon
(def st (tui-make (Random sw 2) 'none (opponent-engine)))
(tui-match! st 1)
((fn (self n) (when (if (tui-engine-to-move? st) (int< n 400) #f) (do (tui-auto-play! st) (Heap collect) (self (+ n 1))))) 0)
(def mt-mat (mat-text (tui-games st)))
(write (str-byte-sub mt-mat 0 66))
```
---
    " 1 point match\n\n Game 1\n White : 0                      Black : 0\n"


### --match takes 1 to the table's length, and not with the lessons or a position

```backgammon
(write (List map (fn (_ args) (backgammon-main (pair "play" args)))
                 (list (list "--match" "0") (list "--match" "26") (list "--match" "five")
                       (list "--match" "3" "--tutorial") (list "--match" "3" "--xgid" "XGID=-b----E-C---eE---c-e----B-:0:0:1:00:0:0:0:0:6"))))
```
---
    (2 2 2 2 2)
