; # x-backgammon -- backgammon on x-lang
;
; ## backgammon/play.x -- a game played a line at a time
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; The dice are rolled for each turn.  A play is typed the way it is
; written, 24/18 13/11; anything else is a command, `help` lists them.
; The opponent, the engine or gnubg, plays the sides no one else does,
; and a roll with only one play is played without asking.
;
; IO is (read say): read takes the prompt and answers the line, or ()
; at the end of the input; say writes text.

(module backgammon/play)

(import x/type/vector)
(import x/sys/gc)
(import x/core/doors int+ int- int* int< int= io-display-to-str str-byte-len str-byte-ref str-byte-sub)
(import backgammon/board WHITE BLACK pos-turn pos-me-pips pos-opp-pips play-text play-find)
(import backgammon/eval eval-ranked eval-contact?)
(import backgammon/opponent opponent-play opponent-double? opponent-take? opponent-note!)
(import backgammon/bearoff bearoff-due? bearoff-solve!)
(import backgammon/cube cube-double? cube-take?)
(import backgammon/game game-new game-pos game-dice game-result game-over? game-turn game-throw
  game-set-dice! game-play! game-undo! game-plays game-cube game-offered? game-to-roll? game-roll!
  game-double! game-take! game-pass! game-past game-crawford?)
(import backgammon/match match-make match-of-game match-length match-winner match-game match-count! match-text match-won-text)
(import backgammon/show board-text)
(import backgammon/record xgid-text xgid-game record-save!)
(import backgammon/lesson lesson-count lesson-title lesson-lines lesson-ask lesson-cube? lesson-game lesson-judge
  lesson-judge-cube)

(def %help
  (Str8 join "\n"
    (list "Type a play the way it is written: 24/18 13/11, 8/5(2), bar/22, 6/off, 24/18*/13."
          "Points are counted from your own home board."
          "Commands:"
          "  board          show the board"
          "  hint           the engine's best plays of your roll"
          "  moves          every legal play of your roll"
          "  pips           both pip counts"
          "  dice DD        set your dice by hand (31, 66)"
          "  roll, double   before your roll, when the cube is yours or in the middle"
          "  take, pass     when you are doubled"
          "  undo           take back your last play"
          "  new            a new game"
          "  white, black   play that side against the engine"
          "  both, none     play both sides, or watch the engine play both"
          "  tutorial       the lessons, then a game as white"
          "  xgid [ID]      the position as an XGID, or play from one"
          "  save FILE      the session's games as a .mat file"
          "  help, quit"
          "")))

; The session: a Vector of the game, the dice's source, who the people
; play, white, black, both or none, the games done with, oldest first,
; the opponent playing the other sides, and the match being played,
; from backgammon/match, or () for money.
(def %s-game 0)
(def %s-rnd 1)
(def %s-human 2)
(def %s-games 3)
(def %s-opp 4)
(def %s-match 5)

(def %get (fn (_ st i) (Vector ref i st)))
(def %put! (fn (_ st i v) (Vector set! i v st)))

(def %read (fn (_ io prompt) ((first io) prompt)))
(def %say (fn (_ io text) ((first (rest io)) text)))

(def %name (fn (_ side) (if (int= side WHITE) "White" "Black")))
(def %dice-text
  (fn (_ d) (Str8 append (io-display-to-str (first d)) "-" (io-display-to-str (first (rest d))))))

; "white", "black", "both" or "none" as the symbol, else ().
(def side-word
  (fn (_ s)
    (match ((str=? s "white") (lit white)) ((str=? s "black") (lit black))
           ((str=? s "both") (lit both)) ((str=? s "none") (lit none)) (#t ()))))

(def %human?
  (fn (_ st side)
    ((fn (_ h) (match ((eq? h (lit both)) #t) ((eq? h (lit none)) #f) ((eq? h (lit white)) (int= side WHITE)) (#t (int= side BLACK))))
     (%get st %s-human))))

; The game being played kept among the session's when it has a play.
(def %keep-game!
  (fn (_ st) ((fn (_ g) (unless (if (null? g) #t (null? (game-past g))) (%put! st %s-games (List append (%get st %s-games) (list g)))))
              (%get st %s-game))))

; The session's games, oldest first, the one being played last.
(def %games
  (fn (_ st) ((fn (_ g) (if (null? (game-past g)) (%get st %s-games) (List append (%get st %s-games) (list g)))) (%get st %s-game))))

; ST playing on in M, a match or () for money; the games kept for a
; .mat file start again when the match changes.
(def %match!
  (fn (_ st m)
    (unless (if (null? m) (null? (%get st %s-match)) (same? m (%get st %s-match)))
      (do (%put! st %s-match m) (%put! st %s-games ())))))

; A new game, of the match when there is one, its score said first: a
; match won starts again, of the same length.
(def %new-game!
  (fn (_ io st)
    (%keep-game! st)
    (%match! st ((fn (_ m) (if (null? m) () (if (null? (match-winner m)) m (match-make (match-length m))))) (%get st %s-match)))
    (def m (%get st %s-match))
    (def g (if (null? m) (game-new (%get st %s-rnd)) (match-game m (%get st %s-rnd))))
    (%put! st %s-game g)
    (unless (null? m) (%say io (Str8 append (match-text m (game-crawford? g)) ".\n")))
    (%say io (Str8 append "White rolls " (io-display-to-str (first (game-dice g)))
               ", Black rolls " (io-display-to-str (first (rest (game-dice g))))
               ": " (%name (game-turn g)) " moves first.\n"))))

; A score as text, its sign shown.
(def %score-text (fn (_ s) (Str8 append (if (int< s 0) "" "+") (io-display-to-str s))))

(def %hint-text
  (fn (_ ranked)
    (def best (first (first ranked)))
    (Str8 join ""
      (List map
        (fn (_ r) (Str8 append "  " (play-text (rest r)) "   " (%score-text (int- (first r) best)) "\n"))
        (List take 3 ranked)))))

; A game's result R, (WINNER POINTS KIND), as a sentence without its
; stop: "Black wins a gammon, 4 points".
(def result-text
  (fn (_ r)
    (def kind (List ref 2 r))
    (def n (first (rest r)))
    (Str8 append (%name (first r)) " wins "
      (match ((int= kind 3) "a backgammon, ") ((int= kind 2) "a gammon, ") (#t ""))
      (if (int= n 1) "1 point" (Str8 append (io-display-to-str n) " points"))
      (if (int= kind 0) (Str8 append ": " (%name (int- 1 (first r))) " passed the double") ""))))

; The game just over said, and in a match counted: the score after it,
; and who has won once a side has.
(def %game-over!
  (fn (_ io st)
    (def g (%get st %s-game))
    (def m (%get st %s-match))
    (%say io (Str8 append (result-text (game-result g)) ".\n"))
    (unless (null? m)
      (match-count! m g (game-result g) 1)
      (%say io (Str8 append (match-text m #f) ".\n"))
      (unless (null? (match-winner m)) (%say io (Str8 append (match-won-text m) ".\n"))))))

; The side to move's play PL made, and said.
(def %play!
  (fn (_ io st pl how)
    (def g (%get st %s-game))
    (%say io (Str8 append (%name (game-turn g)) " " how " " (play-text pl) ".\n"))
    (game-play! g pl)
    (when (game-over? g) (%game-over! io st))
    (Heap collect)))

; The two-digit dice of S, (D1 D2), or ().
(def %dice-word
  (fn (_ s)
    (def die (fn (_ i) ((fn (_ d) (if (if (int< 0 d) (int< d 7) #f) d ())) (int- (str-byte-ref s i) 48))))
    (if (int= (str-byte-len s) 2)
      ((fn (_ a b) (if (if (null? a) #t (null? b)) () (list a b))) (die 0) (die 1))
      ())))

; S without its leading and trailing spaces.
(def %trim
  (fn (_ s)
    (def n (str-byte-len s))
    (def sp? (fn (_ i) (int= (str-byte-ref s i) 32)))
    (def a ((fn (self i) (if (if (int< i n) (sp? i) #f) (self (int+ i 1)) i)) 0))
    (def b ((fn (self i) (if (if (int< a i) (sp? (int- i 1)) #f) (self (int- i 1)) i)) n))
    (str-byte-sub s a (int- b a))))

(def %starts?
  (fn (_ s w) (if (int< (str-byte-len s) (str-byte-len w)) #f (str=? (str-byte-sub s 0 (str-byte-len w)) w))))

; Act on LINE, typed by the side to move: #f to quit, else #t.
(def %command
  (fn (_ io st line)
    (def g (%get st %s-game))
    (def d (game-dice g))
    (match
      ((if (str=? line "quit") #t (str=? line "exit")) #f)
      ((str=? line "help") (do (%say io %help) #t))
      ((str=? line "board") (do (%say io (board-text (game-pos g))) #t))
      ((str=? line "hint")
        (do (%say io (%hint-text (eval-ranked (game-pos g) (first d) (first (rest d)))))
            (when (game-crawford? g) (%say io "  No doubling: the Crawford game.\n"))
            #t))
      ((str=? line "moves")
        (do (List for-each (fn (_ pl) (%say io (Str8 append "  " (play-text pl) "\n"))) (game-plays g)) #t))
      ((str=? line "pips")
        (do (%say io (Str8 append (%name (game-turn g)) " " (io-display-to-str (pos-me-pips (game-pos g)))
                       ", the other side " (io-display-to-str (pos-opp-pips (game-pos g))) "\n")) #t))
      ((%starts? line "dice ")
        ((fn (_ r)
           (if (null? r) (do (%say io "dice takes two dice: dice 31\n") #t)
             (do (game-set-dice! g (first r) (first (rest r))) #t)))
         (%dice-word (%trim (str-byte-sub line 5 (int- (str-byte-len line) 5))))))
      ((str=? line "undo")
        (do (unless (game-undo! g (fn (_ side) (%human? st side))) (%say io "nothing of yours to take back\n")) #t))
      ((str=? line "new") (do (%new-game! io st) #t))
      ((str=? line "xgid") (do (%say io (Str8 append (xgid-text g) "\n")) #t))
      ((if (null? (%get st %s-match)) #f (str=? line "tutorial"))
        (do (%say io "The lessons are played for money, not in a match.\n") #t))
      ((%starts? line "xgid ")
        ((fn (_ ng)
           (if (str? ng) (%say io (Str8 append "Not an XGID: " ng ".\n"))
             (do (%keep-game! st)
                 (%match! st (match-of-game ng))
                 (%put! st %s-game ng)
                 (unless (null? (%get st %s-match)) (%say io (Str8 append (match-text (%get st %s-match) (game-crawford? ng)) ".\n")))))
           #t)
         (xgid-game (%trim (str-byte-sub line 5 (int- (str-byte-len line) 5))) (%get st %s-rnd))))
      ((%starts? line "save ")
        (do (%say io (Str8 append (record-save! (%trim (str-byte-sub line 5 (int- (str-byte-len line) 5))) (%games st)) "\n")) #t))
      ((str=? line "tutorial") (if (%tutorial! io st) (do (%new-game! io st) #t) #f))
      ((List includes? line (list "white" "black" "both" "none"))
        (do (%put! st %s-human (side-word line)) #t))
      (#t
        ((fn (_ found)
           (if (str? found) (do (%say io (Str8 append found ": " line "\n")) #t)
             (do (%play! io st found "plays") #t)))
         (play-find (game-pos g) (first d) (first (rest d)) line))))))

; --- the cube ---------------------------------------------------------------------

(def %one-of? (fn (_ line words) (not (null? (List find (fn (_ w) (str=? w line)) words)))))

(def %take! (fn (_ io g) (game-take! g) (%say io (Str8 append (%name (int- 1 (game-turn g))) " takes: the cube is at " (io-display-to-str (game-cube g)) ".\n"))))

(def %pass!
  (fn (_ io st g)
    (%say io (Str8 append (%name (int- 1 (game-turn g))) " passes.\n"))
    (game-pass! g)
    (%game-over! io st)))

(def %double! (fn (_ io g) (%say io (Str8 append (%name (game-turn g)) " doubles to " (io-display-to-str (int* 2 (game-cube g))) ".\n")) (game-double! g)))

; LINE typed while the cube waits on a person, WORDS what answers it,
; ANSWER! acting on one: #f to quit, else #t.  Commands that need no
; dice still work.
(def %cube-line
  (fn (_ io st line words answer! hint)
    (match
      ((%one-of? line words) (do (answer! line) #t))
      ((str=? line "hint") (do (%say io (Str8 append "Hint: " hint ".\n")) #t))
      ((%one-of? line (list "quit" "exit" "help" "board" "pips" "undo" "new" "white" "black" "both" "none" "xgid")) (%command io st line))
      ((if (%starts? line "xgid ") #t (%starts? line "save ")) (%command io st line))
      (#t (do (%say io (Str8 append (Str8 join " or " (List filter (fn (_ w) (int< 1 (str-byte-len w))) words)) "\n")) #t)))))

; The opponent's CHOICE of G, its note said first when it has one.
(def %opp-choice
  (fn (_ io st choice g)
    (def o (%get st %s-opp))
    ((fn (_ r) ((fn (_ n) (unless (null? n) (%say io (Str8 append n "\n")))) (opponent-note! o)) r) (choice o g))))

; One step while the cube waits: the answer to a double, or the choice
; to roll or double; the opponent's, or read from a person.
(def %cube-step
  (fn (_ io st)
    (def g (%get st %s-game))
    (def cube (io-display-to-str (int* 2 (game-cube g))))
    (if (game-offered? g)
      (if (not (%human? st (int- 1 (game-turn g))))
        (do (if (%opp-choice io st opponent-take? g) (%take! io g) (%pass! io st g)) #t)
        ((fn (_ line)
           (if (null? line) #f
             (%cube-line io st (%trim line) (list "take" "t" "pass" "p" "drop")
               (fn (_ w) (if (%one-of? w (list "take" "t")) (%take! io g) (%pass! io st g)))
               (if (cube-take? g) "take" "pass"))))
         (%read io (Str8 append (%name (game-turn g)) " doubles to " cube ".  " (%name (int- 1 (game-turn g))) ": take or pass> "))))
      (if (not (%human? st (game-turn g)))
        (do (if (%opp-choice io st opponent-double? g) (%double! io g) (game-roll! g)) #t)
        ((fn (_ line)
           (if (null? line) #f
             (%cube-line io st (%trim line) (list "roll" "r" "" "double" "d")
               (fn (_ w) (if (%one-of? w (list "double" "d")) (%double! io g) (game-roll! g)))
               (if (cube-double? g) "double" "roll"))))
         (%read io (Str8 append (board-text (game-pos g)) (%name (game-turn g)) " to roll, the cube at "
                     (io-display-to-str (game-cube g)) ": roll or double> ")))))))

; One step of the session: #f when it is over.
(def %step
  (fn (_ io st)
    (def g (%get st %s-game))
    (match
      ((game-over? g)
        (if (eq? (%get st %s-human) (lit none)) #f
          ((fn (_ line)
             (match ((null? line) #f)
                    ((str=? (%trim line) "new") (do (%new-game! io st) #t))
                    ((str=? (%trim line) "quit") #f)
                    (#t (do (%say io "new or quit\n") #t))))
           (%read io "new or quit> "))))
      ((if (eval-contact? (game-pos g)) #f (bearoff-due?))
        (do (%say io "Solving the bear-off for this machine: about a minute, once.\n")
            (bearoff-solve!)
            #t))
      ((if (game-offered? g) #t (game-to-roll? g)) (%cube-step io st))
      ((not (%human? st (game-turn g)))
        (do (%say io (Str8 append (%name (game-turn g)) " rolls " (%dice-text (game-dice g)) ".\n"))
            (%play! io st (%opp-choice io st opponent-play g) "plays")
            #t))
      ((int= (List length (game-plays g)) 1)
        (do (%say io (Str8 append (%name (game-turn g)) " rolls " (%dice-text (game-dice g)) ".\n"))
            (%play! io st (first (game-plays g)) "must play")
            #t))
      (#t
        ((fn (_ line) (if (null? line) #f (%command io st (%trim line))))
         (%read io (Str8 append (board-text (game-pos g))
                     (%name (game-turn g)) " to play " (%dice-text (game-dice g)) "> ")))))))

; --- the tutorial -----------------------------------------------------------------
;
; Each lesson's card is said, then its play, or its take or pass, read
; until it is right.

(def %card-text
  (fn (_ i)
    (Str8 append (lesson-title i) "\n\n" (Str8 join "\n" (lesson-lines i)) "\n\n" (lesson-ask i)
      "\nhint shows the best, lesson says this again, next goes on, quit stops.\n")))

; LINE, an answer to lesson I's question in G: #t once it is right.
(def %answer
  (fn (_ io g i line)
    (def judged
      (fn (_ j) (%say io (Str8 append (rest j) (if (first j) "\n" "  Try again.\n"))) (first j)))
    (match
      ((lesson-cube? i)
        (match ((%one-of? line (list "take" "t")) (judged (lesson-judge-cube g #t)))
               ((%one-of? line (list "pass" "p" "drop")) (judged (lesson-judge-cube g #f)))
               (#t (do (%say io "take or pass\n") #f))))
      (#t ((fn (_ found) (if (str? found) (do (%say io (Str8 append found ": " line "\n")) #f) (judged (lesson-judge g found))))
           (play-find (game-pos g) (first (game-dice g)) (first (rest (game-dice g))) line))))))

; Lesson I of the session ST: #f to quit, else #t.
(def %lesson
  (fn (_ io st i)
    (def g (lesson-game i (%get st %s-rnd)))
    (def prompt
      (Str8 append (board-text (game-pos g))
        (if (lesson-cube? i)
          (Str8 append (%name (game-turn g)) " doubles to " (io-display-to-str (int* 2 (game-cube g))) ".  "
            (%name (int- 1 (game-turn g))) ": take or pass> ")
          (Str8 append (%name (game-turn g)) " to play " (%dice-text (game-dice g)) "> "))))
    (%say io (%card-text i))
    ((fn (self)
       ((fn (_ line)
          (match
            ((null? line) #f)
            ((%one-of? line (list "quit" "exit")) #f)
            ((str=? line "next") #t)
            ((str=? line "lesson") (do (%say io (%card-text i)) (self)))
            ((str=? line "hint")
              (do (%say io
                    (if (lesson-cube? i) (Str8 append "Hint: " (if (cube-take? g) "take" "pass") ".\n")
                      (%hint-text (eval-ranked (game-pos g) (first (game-dice g)) (first (rest (game-dice g)))))))
                  (self)))
            ((%answer io g i line) #t)
            (#t (self))))
        ((fn (_ line) (if (null? line) () (%trim line))) (%read io prompt)))))))

; The tutorial's lessons in the session ST, played as white: #f to quit,
; else #t.
(def %tutorial!
  (fn (_ io st)
    (%put! st %s-human (lit white))
    ((fn (self i)
       (match ((not (int< i lesson-count)) (do (%say io "That is the tutorial.  A game against the engine follows.\n") #t))
              ((%lesson io st i) (self (int+ i 1)))
              (#t #f)))
     0)))

; The session ST played until it is over: the exit status.
(def %session (fn (_ io st) ((fn (self) (when (%step io st) (self)))) 0))

; A session on IO with the dice from RND, the people playing HUMAN and
; the opponent OPP the other sides, a match to LENGTH points or money
; when it is (); START, when not "", a command run first, as "tutorial"
; or "xgid ID".
(def play-run
  (fn (_ io rnd human start opp length)
    (def st (Vector of () rnd human () opp (if (null? length) () (match-make length))))
    (if (str=? start "") (do (%new-game! io st) (%session io st))
      (do (%put! st %s-game (game-new rnd))
          (if (%command io st start) (%session io st) 0)))))

(provide backgammon/play play-run side-word result-text)
