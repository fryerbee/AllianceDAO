;; title: AllianceDAO
;; version: 1.0.0
;; summary: Strategic partnership coordination with time-locked voting and competing proposal arbitration
;; description:
;;   AllianceDAO enables on-chain strategic partnership management through a governance
;;   system that supports time-locked voting windows, competing proposal arbitration,
;;   membership management, and alliance lifecycle coordination. Partners submit
;;   proposals that may compete with each other; arbitration resolves conflicts by
;;   choosing the dominant proposal based on weighted vote tallies.

;; =============================
;; CONSTANTS
;; =============================

;; Roles
(define-constant ROLE-ADMIN u1)
(define-constant ROLE-PARTNER u2)
(define-constant ROLE-ARBITRATOR u3)

;; Proposal states
(define-constant STATE-PENDING    u0)
(define-constant STATE-ACTIVE     u1)
(define-constant STATE-TIMELOCKED u2)
(define-constant STATE-COMPETING  u3)
(define-constant STATE-PASSED     u4)
(define-constant STATE-REJECTED   u5)
(define-constant STATE-ARBITRATED u6)
(define-constant STATE-EXECUTED   u7)
(define-constant STATE-CANCELLED  u8)

;; Voting options
(define-constant VOTE-YES u1)
(define-constant VOTE-NO  u2)
(define-constant VOTE-ABSTAIN u3)

;; Timing (in blocks)
(define-constant VOTING-DURATION        u144)   ;; ~1 day  (144 blocks)
(define-constant TIMELOCK-DURATION      u72)    ;; ~12 hours
(define-constant ARBITRATION-WINDOW     u72)    ;; ~12 hours for arbitration decision
(define-constant EXECUTION-DELAY        u144)   ;; ~1 day after timelock passes

;; Governance thresholds
(define-constant QUORUM-THRESHOLD       u30)    ;; 30% of total voting weight required
(define-constant PASS-THRESHOLD         u51)    ;; >50% YES of votes cast (non-abstain)
(define-constant COMPETING-THRESHOLD    u10)    ;; 10% votes apart triggers competing state

;; Error codes
(define-constant ERR-NOT-AUTHORIZED          (err u100))
(define-constant ERR-ALREADY-MEMBER          (err u101))
(define-constant ERR-NOT-MEMBER              (err u102))
(define-constant ERR-PROPOSAL-NOT-FOUND      (err u103))
(define-constant ERR-INVALID-STATE           (err u104))
(define-constant ERR-VOTING-CLOSED           (err u105))
(define-constant ERR-ALREADY-VOTED           (err u106))
(define-constant ERR-INVALID-VOTE            (err u107))
(define-constant ERR-TIMELOCK-ACTIVE         (err u108))
(define-constant ERR-TIMELOCK-NOT-PASSED     (err u109))
(define-constant ERR-NO-COMPETING-PROPOSAL   (err u110))
(define-constant ERR-COMPETING-ALREADY-SET   (err u111))
(define-constant ERR-ARBITRATION-WINDOW-OPEN (err u112))
(define-constant ERR-SAME-PROPOSAL           (err u113))
(define-constant ERR-ZERO-WEIGHT             (err u114))
(define-constant ERR-INVALID-PARAM           (err u115))
(define-constant ERR-EXECUTION-DELAY         (err u116))
(define-constant ERR-ALREADY-ARBITRATOR      (err u117))
(define-constant ERR-NOT-ARBITRATOR          (err u118))

;; =============================
;; DATA VARIABLES
;; =============================

;; Contract deployer as initial admin
(define-data-var contract-admin principal tx-sender)

;; Counters
(define-data-var proposal-nonce  uint u0)
(define-data-var member-count    uint u0)
(define-data-var total-weight    uint u0)   ;; Sum of all member voting weights

;; Global DAO state
(define-data-var dao-name        (string-ascii 64) "AllianceDAO")
(define-data-var dao-active      bool true)

;; =============================
;; DATA MAPS
;; =============================

;; Member registry: principal -> member info
(define-map members
    principal
    {
        role:           uint,       ;; ROLE-ADMIN | ROLE-PARTNER | ROLE-ARBITRATOR
        voting-weight:  uint,       ;; Relative voting power (e.g., 1-100)
        joined-at:      uint,       ;; Block height when joined
        active:         bool
    }
)

;; Arbitrators set
(define-map arbitrators principal bool)

;; Proposals
(define-map proposals
    uint   ;; proposal-id
    {
        proposer:           principal,
        title:              (string-ascii 128),
        description:        (string-utf8 1024),
        state:              uint,
        created-at:         uint,
        voting-start:       uint,
        voting-end:         uint,
        timelock-end:       uint,      ;; block height when timelock expires
        execution-after:    uint,      ;; earliest block for execution after timelock
        yes-votes:          uint,      ;; total weight of YES votes
        no-votes:           uint,      ;; total weight of NO votes
        abstain-votes:      uint,
        competing-with:     (optional uint),   ;; id of competing proposal (if any)
        arbitrated-winner:  (optional uint),   ;; winning proposal-id after arbitration
        executed:           bool
    }
)

;; Vote ledger: (proposal-id, voter) -> vote option
(define-map votes
    { proposal-id: uint, voter: principal }
    {
        option:  uint,   ;; VOTE-YES | VOTE-NO | VOTE-ABSTAIN
        weight:  uint,
        cast-at: uint
    }
)

;; Alliance partnerships: (partner-a, partner-b) -> partnership info
(define-map partnerships
    { partner-a: principal, partner-b: principal }
    {
        proposal-id:   uint,
        established-at: uint,
        active:        bool,
        terms:         (string-utf8 512)
    }
)

;; =============================
;; PRIVATE HELPERS
;; =============================

(define-private (is-admin (caller principal))
    (match (map-get? members caller)
        member (and (get active member) (is-eq (get role member) ROLE-ADMIN))
        false
    )
)

(define-private (is-active-member (caller principal))
    (match (map-get? members caller)
        member (get active member)
        false
    )
)

(define-private (is-arbitrator (caller principal))
    (default-to false (map-get? arbitrators caller))
)

(define-private (get-member-weight (caller principal))
    (match (map-get? members caller)
        member (if (get active member) (get voting-weight member) u0)
        u0
    )
)

;; Compute integer percentage: (numerator * 100) / denominator
(define-private (pct (numerator uint) (denominator uint))
    (if (is-eq denominator u0)
        u0
        (/ (* numerator u100) denominator)
    )
)

;; Check whether quorum has been reached for a proposal
(define-private (quorum-reached (proposal-id uint))
    (match (map-get? proposals proposal-id)
        p   (let (
                (total-cast  (+ (+ (get yes-votes p) (get no-votes p)) (get abstain-votes p)))
                (tw          (var-get total-weight))
             )
             (>= (pct total-cast tw) QUORUM-THRESHOLD))
        false
    )
)

;; Determine if YES votes win among non-abstain votes
(define-private (yes-wins (yes uint) (no uint))
    (let ((decisive (+ yes no)))
        (if (is-eq decisive u0)
            false
            (>= (pct yes decisive) PASS-THRESHOLD)
        )
    )
)

;; Next proposal id
(define-private (next-proposal-id)
    (let ((nid (+ (var-get proposal-nonce) u1)))
        (var-set proposal-nonce nid)
        nid
    )
)

;; =============================
;; MEMBERSHIP MANAGEMENT
;; =============================

;; Add the contract deployer as the first admin
(define-private (init-admin)
    (let ((admin tx-sender))
        (map-set members admin {
            role:          ROLE-ADMIN,
            voting-weight: u10,
            joined-at:     stacks-block-height,
            active:        true
        })
        (var-set total-weight u10)
        (var-set member-count u1)
    )
)

;; Add a new member (admin only)
(define-public (add-member (new-member principal) (role uint) (weight uint))
    (begin
        (asserts! (is-admin tx-sender)          ERR-NOT-AUTHORIZED)
        (asserts! (is-none (map-get? members new-member)) ERR-ALREADY-MEMBER)
        (asserts! (or (is-eq role ROLE-PARTNER)
                      (or (is-eq role ROLE-ADMIN) (is-eq role ROLE-ARBITRATOR)))
                  ERR-INVALID-PARAM)
        (asserts! (> weight u0)                 ERR-ZERO-WEIGHT)
        (map-set members new-member {
            role:          role,
            voting-weight: weight,
            joined-at:     stacks-block-height,
            active:        true
        })
        (if (is-eq role ROLE-ARBITRATOR)
            (map-set arbitrators new-member true)
            false
        )
        (var-set total-weight  (+ (var-get total-weight) weight))
        (var-set member-count  (+ (var-get member-count) u1))
        (ok true)
    )
)

;; Deactivate a member (admin only)
(define-public (remove-member (target principal))
    (begin
        (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
        (match (map-get? members target)
            m   (begin
                    (map-set members target (merge m { active: false }))
                    (var-set total-weight
                        (if (>= (var-get total-weight) (get voting-weight m))
                            (- (var-get total-weight) (get voting-weight m))
                            u0))
                    (map-delete arbitrators target)
                    (ok true)
                )
            ERR-NOT-MEMBER
        )
    )
)

;; Update a member's voting weight (admin only)
(define-public (update-member-weight (target principal) (new-weight uint))
    (begin
        (asserts! (is-admin tx-sender)  ERR-NOT-AUTHORIZED)
        (asserts! (> new-weight u0)     ERR-ZERO-WEIGHT)
        (match (map-get? members target)
            m   (let ((old-weight (get voting-weight m)))
                    (map-set members target (merge m { voting-weight: new-weight }))
                    (var-set total-weight
                        (+ (- (var-get total-weight)
                              (if (>= (var-get total-weight) old-weight) old-weight u0))
                           new-weight))
                    (ok true)
                )
            ERR-NOT-MEMBER
        )
    )
)

;; =============================
;; PROPOSAL LIFECYCLE
;; =============================

;; Submit a new proposal (active members only)
(define-public (submit-proposal
    (title       (string-ascii 128))
    (description (string-utf8 1024)))
    (begin
        (asserts! (var-get dao-active)          ERR-NOT-AUTHORIZED)
        (asserts! (is-active-member tx-sender)  ERR-NOT-MEMBER)
        (let (
            (pid          (next-proposal-id))
            (v-start      (+ stacks-block-height u1))
            (v-end        (+ stacks-block-height VOTING-DURATION))
            (tl-end       (+ stacks-block-height (+ VOTING-DURATION TIMELOCK-DURATION)))
            (exec-after   (+ stacks-block-height (+ VOTING-DURATION (+ TIMELOCK-DURATION EXECUTION-DELAY))))
        )
        (map-set proposals pid {
            proposer:          tx-sender,
            title:             title,
            description:       description,
            state:             STATE-ACTIVE,
            created-at:        stacks-block-height,
            voting-start:      v-start,
            voting-end:        v-end,
            timelock-end:      tl-end,
            execution-after:   exec-after,
            yes-votes:         u0,
            no-votes:          u0,
            abstain-votes:     u0,
            competing-with:    none,
            arbitrated-winner: none,
            executed:          false
        })
        (ok pid))
    )
)

;; Cancel own proposal (proposer) or any proposal (admin)
(define-public (cancel-proposal (proposal-id uint))
    (match (map-get? proposals proposal-id)
        p   (begin
                (asserts!
                    (or (is-eq tx-sender (get proposer p)) (is-admin tx-sender))
                    ERR-NOT-AUTHORIZED)
                (asserts!
                    (or (is-eq (get state p) STATE-ACTIVE)
                        (is-eq (get state p) STATE-PENDING))
                    ERR-INVALID-STATE)
                (map-set proposals proposal-id (merge p { state: STATE-CANCELLED }))
                (ok true)
            )
        ERR-PROPOSAL-NOT-FOUND
    )
)

;; =============================
;; VOTING
;; =============================

;; Cast a vote on an active proposal
(define-public (cast-vote (proposal-id uint) (vote-option uint))
    (begin
        (asserts! (is-active-member tx-sender) ERR-NOT-MEMBER)
        (asserts!
            (or (is-eq vote-option VOTE-YES)
                (or (is-eq vote-option VOTE-NO) (is-eq vote-option VOTE-ABSTAIN)))
            ERR-INVALID-VOTE)
        (asserts!
            (is-none (map-get? votes { proposal-id: proposal-id, voter: tx-sender }))
            ERR-ALREADY-VOTED)
        (match (map-get? proposals proposal-id)
            p   (begin
                    (asserts! (is-eq (get state p) STATE-ACTIVE) ERR-INVALID-STATE)
                    (asserts! (<= stacks-block-height (get voting-end p))  ERR-VOTING-CLOSED)
                    (asserts! (>= stacks-block-height (get voting-start p)) ERR-VOTING-CLOSED)
                    (let ((w (get-member-weight tx-sender)))
                        (asserts! (> w u0) ERR-ZERO-WEIGHT)
                        ;; Record vote
                        (map-set votes
                            { proposal-id: proposal-id, voter: tx-sender }
                            { option: vote-option, weight: w, cast-at: stacks-block-height })
                        ;; Update tallies
                        (map-set proposals proposal-id
                            (merge p
                                (if (is-eq vote-option VOTE-YES)
                                    { yes-votes: (+ (get yes-votes p) w), no-votes: (get no-votes p), abstain-votes: (get abstain-votes p) }
                                    (if (is-eq vote-option VOTE-NO)
                                        { yes-votes: (get yes-votes p), no-votes: (+ (get no-votes p) w), abstain-votes: (get abstain-votes p) }
                                        { yes-votes: (get yes-votes p), no-votes: (get no-votes p), abstain-votes: (+ (get abstain-votes p) w) }
                                    )
                                )
                            )
                        )
                        (ok true)
                    )
                )
            ERR-PROPOSAL-NOT-FOUND
        )
    )
)

;; =============================
;; COMPETING PROPOSALS / ARBITRATION
;; =============================

;; Flag two proposals as competing (admin only)
;; This transitions both proposals to STATE-COMPETING and starts the arbitration clock
(define-public (flag-competing (proposal-a uint) (proposal-b uint))
    (begin
        (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
        (asserts! (not (is-eq proposal-a proposal-b)) ERR-SAME-PROPOSAL)
        (match (map-get? proposals proposal-a)
            pa  (match (map-get? proposals proposal-b)
                    pb  (begin
                            (asserts!
                                (or (is-eq (get state pa) STATE-ACTIVE)
                                    (is-eq (get state pa) STATE-TIMELOCKED))
                                ERR-INVALID-STATE)
                            (asserts!
                                (or (is-eq (get state pb) STATE-ACTIVE)
                                    (is-eq (get state pb) STATE-TIMELOCKED))
                                ERR-INVALID-STATE)
                            (asserts! (is-none (get competing-with pa)) ERR-COMPETING-ALREADY-SET)
                            (asserts! (is-none (get competing-with pb)) ERR-COMPETING-ALREADY-SET)
                            ;; Extend both voting windows to same end block if needed
                            (let ((shared-end (+ stacks-block-height ARBITRATION-WINDOW)))
                                (map-set proposals proposal-a
                                    (merge pa {
                                        state:         STATE-COMPETING,
                                        competing-with: (some proposal-b),
                                        voting-end:    shared-end
                                    }))
                                (map-set proposals proposal-b
                                    (merge pb {
                                        state:          STATE-COMPETING,
                                        competing-with: (some proposal-a),
                                        voting-end:     shared-end
                                    }))
                                (ok true)
                            )
                        )
                    ERR-PROPOSAL-NOT-FOUND
                )
            ERR-PROPOSAL-NOT-FOUND
        )
    )
)

;; Arbitrator resolves competing proposals by picking the winner
;; Can only be called after the shared voting window closes
(define-public (arbitrate (proposal-a uint) (proposal-b uint))
    (begin
        (asserts! (is-arbitrator tx-sender) ERR-NOT-ARBITRATOR)
        (asserts! (not (is-eq proposal-a proposal-b)) ERR-SAME-PROPOSAL)
        (match (map-get? proposals proposal-a)
            pa  (match (map-get? proposals proposal-b)
                    pb  (begin
                            (asserts! (is-eq (get state pa) STATE-COMPETING) ERR-INVALID-STATE)
                            (asserts! (is-eq (get state pb) STATE-COMPETING) ERR-INVALID-STATE)
                            (asserts! (> stacks-block-height (get voting-end pa)) ERR-ARBITRATION-WINDOW-OPEN)
                            (asserts!
                                (is-eq (get competing-with pa) (some proposal-b))
                                ERR-NO-COMPETING-PROPOSAL)
                            ;; Determine winner by total yes-votes weight
                            (let (
                                (winner-id
                                    (if (>= (get yes-votes pa) (get yes-votes pb))
                                        proposal-a
                                        proposal-b))
                                (loser-id
                                    (if (>= (get yes-votes pa) (get yes-votes pb))
                                        proposal-b
                                        proposal-a))
                                (winner-p
                                    (if (>= (get yes-votes pa) (get yes-votes pb)) pa pb))
                                (loser-p
                                    (if (>= (get yes-votes pa) (get yes-votes pb)) pb pa))
                                (tl-end      (+ stacks-block-height TIMELOCK-DURATION))
                                (exec-after  (+ stacks-block-height (+ TIMELOCK-DURATION EXECUTION-DELAY)))
                            )
                            ;; Mark winner as time-locked (entering execution pipeline)
                            (map-set proposals winner-id
                                (merge winner-p {
                                    state:             STATE-ARBITRATED,
                                    arbitrated-winner: (some winner-id),
                                    timelock-end:      tl-end,
                                    execution-after:   exec-after
                                }))
                            ;; Reject loser
                            (map-set proposals loser-id
                                (merge loser-p {
                                    state:             STATE-REJECTED,
                                    arbitrated-winner: (some winner-id)
                                }))
                            (ok winner-id))
                        )
                    ERR-PROPOSAL-NOT-FOUND
                )
            ERR-PROPOSAL-NOT-FOUND
        )
    )
)

;; =============================
;; TIMELOCK & FINALIZATION
;; =============================

;; Transition a completed vote into time-locked state (any member can trigger)
(define-public (finalize-vote (proposal-id uint))
    (begin
        (asserts! (is-active-member tx-sender) ERR-NOT-MEMBER)
        (match (map-get? proposals proposal-id)
            p   (begin
                    (asserts! (is-eq (get state p) STATE-ACTIVE) ERR-INVALID-STATE)
                    (asserts! (> stacks-block-height (get voting-end p)) ERR-VOTING-CLOSED)
                    (asserts! (quorum-reached proposal-id) ERR-INVALID-STATE)
                    (let ((passed (yes-wins (get yes-votes p) (get no-votes p))))
                        (if passed
                            (map-set proposals proposal-id
                                (merge p { state: STATE-TIMELOCKED }))
                            (map-set proposals proposal-id
                                (merge p { state: STATE-REJECTED }))
                        )
                        (ok passed)
                    )
                )
            ERR-PROPOSAL-NOT-FOUND
        )
    )
)

;; Execute a passed/arbitrated proposal after the timelock and execution delay have elapsed
;; Execution records a partnership between proposer and DAO admin
(define-public (execute-proposal (proposal-id uint) (partner principal) (terms (string-utf8 512)))
    (begin
        (asserts! (is-active-member tx-sender) ERR-NOT-MEMBER)
        (match (map-get? proposals proposal-id)
            p   (begin
                    (asserts!
                        (or (is-eq (get state p) STATE-TIMELOCKED)
                            (is-eq (get state p) STATE-ARBITRATED))
                        ERR-INVALID-STATE)
                    (asserts! (not (get executed p))            ERR-INVALID-STATE)
                    (asserts! (> stacks-block-height (get timelock-end p))    ERR-TIMELOCK-ACTIVE)
                    (asserts! (>= stacks-block-height (get execution-after p)) ERR-EXECUTION-DELAY)
                    ;; Record partnership
                    (map-set partnerships
                        { partner-a: (get proposer p), partner-b: partner }
                        {
                            proposal-id:    proposal-id,
                            established-at: stacks-block-height,
                            active:         true,
                            terms:          terms
                        }
                    )
                    ;; Mark proposal as executed
                    (map-set proposals proposal-id
                        (merge p { state: STATE-EXECUTED, executed: true }))
                    (ok true)
                )
            ERR-PROPOSAL-NOT-FOUND
        )
    )
)

;; Dissolve an existing partnership (admin only)
(define-public (dissolve-partnership (partner-a principal) (partner-b principal))
    (begin
        (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
        (match (map-get? partnerships { partner-a: partner-a, partner-b: partner-b })
            ps  (begin
                    (map-set partnerships
                        { partner-a: partner-a, partner-b: partner-b }
                        (merge ps { active: false }))
                    (ok true)
                )
            (err u404)
        )
    )
)

;; =============================
;; READ-ONLY FUNCTIONS
;; =============================

(define-read-only (get-proposal (proposal-id uint))
    (map-get? proposals proposal-id)
)

(define-read-only (get-member (who principal))
    (map-get? members who)
)

(define-read-only (get-vote (proposal-id uint) (voter principal))
    (map-get? votes { proposal-id: proposal-id, voter: voter })
)

(define-read-only (get-partnership (partner-a principal) (partner-b principal))
    (map-get? partnerships { partner-a: partner-a, partner-b: partner-b })
)

(define-read-only (get-dao-stats)
    {
        name:          (var-get dao-name),
        active:        (var-get dao-active),
        member-count:  (var-get member-count),
        total-weight:  (var-get total-weight),
        proposal-count: (var-get proposal-nonce)
    }
)

(define-read-only (is-voting-open (proposal-id uint))
    (match (map-get? proposals proposal-id)
        p   (and
                (is-eq (get state p) STATE-ACTIVE)
                (>= stacks-block-height (get voting-start p))
                (<= stacks-block-height (get voting-end p)))
        false
    )
)

(define-read-only (get-vote-summary (proposal-id uint))
    (match (map-get? proposals proposal-id)
        p   (some {
                yes-votes:    (get yes-votes p),
                no-votes:     (get no-votes p),
                abstain-votes: (get abstain-votes p),
                total-cast:   (+ (+ (get yes-votes p) (get no-votes p)) (get abstain-votes p)),
                quorum-met:   (quorum-reached proposal-id),
                would-pass:   (yes-wins (get yes-votes p) (get no-votes p)),
                state:        (get state p)
            })
        none
    )
)

(define-read-only (timelock-remaining (proposal-id uint))
    (match (map-get? proposals proposal-id)
        p   (if (> (get timelock-end p) stacks-block-height)
                (some (- (get timelock-end p) stacks-block-height))
                (some u0))
        none
    )
)

;; =============================
;; CONTRACT INITIALIZATION
;; =============================

(begin
    (init-admin)
)
