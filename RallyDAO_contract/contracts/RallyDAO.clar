;; title: RallyDAO
;; version: 1.0.0
;; summary: Decentralized group-activity planning, entertainment slates, and social-calendar coordination
;; description: RallyDAO enables communities to propose activities, vote on entertainment
;;   slates, RSVP to events, and coordinate shared social calendars on-chain.

;; ==========================================
;; Constants
;; ==========================================

;; Contract deployer / admin
(define-constant CONTRACT_OWNER tx-sender)

;; Error codes
(define-constant ERR_NOT_AUTHORIZED (err u100))
(define-constant ERR_NOT_FOUND (err u101))
(define-constant ERR_ALREADY_EXISTS (err u102))
(define-constant ERR_INVALID_PARAMS (err u103))
(define-constant ERR_EVENT_CLOSED (err u104))
(define-constant ERR_ALREADY_RSVPD (err u105))
(define-constant ERR_VOTING_CLOSED (err u106))
(define-constant ERR_ALREADY_VOTED (err u107))
(define-constant ERR_SLATE_FINALIZED (err u108))
(define-constant ERR_NOT_MEMBER (err u109))
(define-constant ERR_CAPACITY_REACHED (err u110))
(define-constant ERR_EVENT_NOT_STARTED (err u111))

;; Event status values
(define-constant STATUS_OPEN u1)
(define-constant STATUS_CLOSED u2)
(define-constant STATUS_CANCELLED u3)

;; ==========================================
;; Data Variables
;; ==========================================

;; Auto-incrementing counters
(define-data-var next-event-id uint u1)
(define-data-var next-slate-id uint u1)
(define-data-var next-group-id uint u1)
(define-data-var total-events-created uint u0)
(define-data-var total-groups-created uint u0)

;; ==========================================
;; Data Maps
;; ==========================================

;; Groups - a community that plans activities together
(define-map groups
  uint ;; group-id
  {
    name: (string-ascii 64),
    description: (string-ascii 256),
    creator: principal,
    member-count: uint,
    created-at: uint
  }
)

;; Group membership
(define-map group-members
  { group-id: uint, member: principal }
  { joined-at: uint, is-admin: bool }
)

;; Events - a planned activity or gathering
(define-map events
  uint ;; event-id
  {
    group-id: uint,
    title: (string-ascii 128),
    description: (string-ascii 256),
    organizer: principal,
    location: (string-ascii 128),
    event-time: uint,
    capacity: uint,
    rsvp-count: uint,
    status: uint,
    created-at: uint
  }
)

;; RSVP tracking
(define-map rsvps
  { event-id: uint, attendee: principal }
  { rsvp-at: uint }
)

;; Entertainment Slates - a curated set of activity options to vote on
(define-map slates
  uint ;; slate-id
  {
    group-id: uint,
    title: (string-ascii 128),
    creator: principal,
    option-count: uint,
    total-votes: uint,
    vote-deadline: uint,
    finalized: bool,
    winning-option: uint,
    created-at: uint
  }
)

;; Slate options (up to 10 per slate)
(define-map slate-options
  { slate-id: uint, option-id: uint }
  {
    description: (string-ascii 128),
    vote-count: uint
  }
)

;; Vote tracking per slate
(define-map slate-votes
  { slate-id: uint, voter: principal }
  { option-id: uint, voted-at: uint }
)

;; ==========================================
;; Private Functions
;; ==========================================

;; Check if caller is a member of a group
(define-private (is-group-member (group-id uint) (who principal))
  (is-some (map-get? group-members { group-id: group-id, member: who }))
)

;; Check if caller is a group admin
(define-private (is-group-admin (group-id uint) (who principal))
  (match (map-get? group-members { group-id: group-id, member: who })
    member-data (get is-admin member-data)
    false
  )
)

;; ==========================================
;; Public Functions - Groups
;; ==========================================

;; Create a new group; creator becomes first member and admin
(define-public (create-group
    (name (string-ascii 64))
    (description (string-ascii 256))
  )
  (let
    (
      (group-id (var-get next-group-id))
    )
    ;; Validate inputs
    (asserts! (> (len name) u0) ERR_INVALID_PARAMS)

    ;; Store group
    (map-set groups group-id {
      name: name,
      description: description,
      creator: tx-sender,
      member-count: u1,
      created-at: stacks-block-height
    })

    ;; Add creator as admin member
    (map-set group-members
      { group-id: group-id, member: tx-sender }
      { joined-at: stacks-block-height, is-admin: true }
    )

    ;; Increment counters
    (var-set next-group-id (+ group-id u1))
    (var-set total-groups-created (+ (var-get total-groups-created) u1))

    (ok group-id)
  )
)

;; Join an existing group
(define-public (join-group (group-id uint))
  (let
    (
      (group (unwrap! (map-get? groups group-id) ERR_NOT_FOUND))
    )
    ;; Must not already be a member
    (asserts! (not (is-group-member group-id tx-sender)) ERR_ALREADY_EXISTS)

    ;; Add member
    (map-set group-members
      { group-id: group-id, member: tx-sender }
      { joined-at: stacks-block-height, is-admin: false }
    )

    ;; Update member count
    (map-set groups group-id
      (merge group { member-count: (+ (get member-count group) u1) })
    )

    (ok true)
  )
)

;; Promote a member to admin (only existing admin can do this)
(define-public (promote-to-admin (group-id uint) (member principal))
  (let
    (
      (member-data (unwrap! (map-get? group-members { group-id: group-id, member: member }) ERR_NOT_MEMBER))
    )
    (asserts! (is-group-admin group-id tx-sender) ERR_NOT_AUTHORIZED)
    (map-set group-members
      { group-id: group-id, member: member }
      (merge member-data { is-admin: true })
    )
    (ok true)
  )
)

;; ==========================================
;; Public Functions - Events
;; ==========================================

;; Create a new event within a group
(define-public (create-event
    (group-id uint)
    (title (string-ascii 128))
    (description (string-ascii 256))
    (location (string-ascii 128))
    (event-time uint)
    (capacity uint)
  )
  (let
    (
      (event-id (var-get next-event-id))
    )
    ;; Must be a member of the group
    (asserts! (is-group-member group-id tx-sender) ERR_NOT_MEMBER)
    ;; Validate
    (asserts! (> (len title) u0) ERR_INVALID_PARAMS)
    (asserts! (> capacity u0) ERR_INVALID_PARAMS)

    ;; Store event
    (map-set events event-id {
      group-id: group-id,
      title: title,
      description: description,
      organizer: tx-sender,
      location: location,
      event-time: event-time,
      capacity: capacity,
      rsvp-count: u0,
      status: STATUS_OPEN,
      created-at: stacks-block-height
    })

    ;; Increment
    (var-set next-event-id (+ event-id u1))
    (var-set total-events-created (+ (var-get total-events-created) u1))

    (ok event-id)
  )
)

;; RSVP to an event
(define-public (rsvp-event (event-id uint))
  (let
    (
      (event (unwrap! (map-get? events event-id) ERR_NOT_FOUND))
    )
    ;; Event must be open
    (asserts! (is-eq (get status event) STATUS_OPEN) ERR_EVENT_CLOSED)
    ;; Must be a group member
    (asserts! (is-group-member (get group-id event) tx-sender) ERR_NOT_MEMBER)
    ;; Must not have already RSVP'd
    (asserts! (is-none (map-get? rsvps { event-id: event-id, attendee: tx-sender })) ERR_ALREADY_RSVPD)
    ;; Check capacity
    (asserts! (< (get rsvp-count event) (get capacity event)) ERR_CAPACITY_REACHED)

    ;; Record RSVP
    (map-set rsvps
      { event-id: event-id, attendee: tx-sender }
      { rsvp-at: stacks-block-height }
    )

    ;; Update RSVP count
    (map-set events event-id
      (merge event { rsvp-count: (+ (get rsvp-count event) u1) })
    )

    (ok true)
  )
)

;; Cancel RSVP
(define-public (cancel-rsvp (event-id uint))
  (let
    (
      (event (unwrap! (map-get? events event-id) ERR_NOT_FOUND))
    )
    ;; Must have an existing RSVP
    (asserts! (is-some (map-get? rsvps { event-id: event-id, attendee: tx-sender })) ERR_NOT_FOUND)

    ;; Remove RSVP
    (map-delete rsvps { event-id: event-id, attendee: tx-sender })

    ;; Decrement count
    (map-set events event-id
      (merge event { rsvp-count: (- (get rsvp-count event) u1) })
    )

    (ok true)
  )
)

;; Close an event (organizer or group admin only)
(define-public (close-event (event-id uint))
  (let
    (
      (event (unwrap! (map-get? events event-id) ERR_NOT_FOUND))
    )
    (asserts! (or
      (is-eq tx-sender (get organizer event))
      (is-group-admin (get group-id event) tx-sender)
    ) ERR_NOT_AUTHORIZED)

    (map-set events event-id
      (merge event { status: STATUS_CLOSED })
    )

    (ok true)
  )
)

;; Cancel an event (organizer or group admin only)
(define-public (cancel-event (event-id uint))
  (let
    (
      (event (unwrap! (map-get? events event-id) ERR_NOT_FOUND))
    )
    (asserts! (or
      (is-eq tx-sender (get organizer event))
      (is-group-admin (get group-id event) tx-sender)
    ) ERR_NOT_AUTHORIZED)

    (map-set events event-id
      (merge event { status: STATUS_CANCELLED })
    )

    (ok true)
  )
)

;; ==========================================
;; Public Functions - Entertainment Slates
;; ==========================================

;; Create a new slate with up to 4 options for voting
(define-public (create-slate
    (group-id uint)
    (title (string-ascii 128))
    (option-1 (string-ascii 128))
    (option-2 (string-ascii 128))
    (option-3 (string-ascii 128))
    (option-4 (string-ascii 128))
    (vote-deadline uint)
  )
  (let
    (
      (slate-id (var-get next-slate-id))
    )
    ;; Must be a group member
    (asserts! (is-group-member group-id tx-sender) ERR_NOT_MEMBER)
    (asserts! (> (len title) u0) ERR_INVALID_PARAMS)
    (asserts! (> vote-deadline stacks-block-height) ERR_INVALID_PARAMS)

    ;; Store the slate
    (map-set slates slate-id {
      group-id: group-id,
      title: title,
      creator: tx-sender,
      option-count: u4,
      total-votes: u0,
      vote-deadline: vote-deadline,
      finalized: false,
      winning-option: u0,
      created-at: stacks-block-height
    })

    ;; Store the 4 options
    (map-set slate-options { slate-id: slate-id, option-id: u1 }
      { description: option-1, vote-count: u0 })
    (map-set slate-options { slate-id: slate-id, option-id: u2 }
      { description: option-2, vote-count: u0 })
    (map-set slate-options { slate-id: slate-id, option-id: u3 }
      { description: option-3, vote-count: u0 })
    (map-set slate-options { slate-id: slate-id, option-id: u4 }
      { description: option-4, vote-count: u0 })

    ;; Increment
    (var-set next-slate-id (+ slate-id u1))

    (ok slate-id)
  )
)

;; Vote on a slate option
(define-public (vote-on-slate (slate-id uint) (option-id uint))
  (let
    (
      (slate (unwrap! (map-get? slates slate-id) ERR_NOT_FOUND))
      (option (unwrap! (map-get? slate-options { slate-id: slate-id, option-id: option-id }) ERR_NOT_FOUND))
    )
    ;; Must be a group member
    (asserts! (is-group-member (get group-id slate) tx-sender) ERR_NOT_MEMBER)
    ;; Voting must still be open
    (asserts! (<= stacks-block-height (get vote-deadline slate)) ERR_VOTING_CLOSED)
    ;; Slate must not be finalized
    (asserts! (not (get finalized slate)) ERR_SLATE_FINALIZED)
    ;; Must not have voted already
    (asserts! (is-none (map-get? slate-votes { slate-id: slate-id, voter: tx-sender })) ERR_ALREADY_VOTED)

    ;; Record vote
    (map-set slate-votes
      { slate-id: slate-id, voter: tx-sender }
      { option-id: option-id, voted-at: stacks-block-height }
    )

    ;; Increment vote count on the option
    (map-set slate-options
      { slate-id: slate-id, option-id: option-id }
      (merge option { vote-count: (+ (get vote-count option) u1) })
    )

    ;; Update total votes on slate
    (map-set slates slate-id
      (merge slate { total-votes: (+ (get total-votes slate) u1) })
    )

    (ok true)
  )
)

;; Finalize a slate - determines the winning option (creator or admin only, after deadline)
(define-public (finalize-slate (slate-id uint) (winning-option uint))
  (let
    (
      (slate (unwrap! (map-get? slates slate-id) ERR_NOT_FOUND))
    )
    ;; Must be creator or group admin
    (asserts! (or
      (is-eq tx-sender (get creator slate))
      (is-group-admin (get group-id slate) tx-sender)
    ) ERR_NOT_AUTHORIZED)
    ;; Deadline must have passed
    (asserts! (> stacks-block-height (get vote-deadline slate)) ERR_EVENT_NOT_STARTED)
    ;; Must not already be finalized
    (asserts! (not (get finalized slate)) ERR_SLATE_FINALIZED)
    ;; Winning option must be valid
    (asserts! (and (>= winning-option u1) (<= winning-option (get option-count slate))) ERR_INVALID_PARAMS)

    ;; Finalize
    (map-set slates slate-id
      (merge slate { finalized: true, winning-option: winning-option })
    )

    (ok true)
  )
)

;; ==========================================
;; Read-Only Functions
;; ==========================================

;; Get group details
(define-read-only (get-group (group-id uint))
  (map-get? groups group-id)
)

;; Get event details
(define-read-only (get-event (event-id uint))
  (map-get? events event-id)
)

;; Check if a user has RSVP'd to an event
(define-read-only (get-rsvp (event-id uint) (attendee principal))
  (map-get? rsvps { event-id: event-id, attendee: attendee })
)

;; Get slate details
(define-read-only (get-slate (slate-id uint))
  (map-get? slates slate-id)
)

;; Get a slate option
(define-read-only (get-slate-option (slate-id uint) (option-id uint))
  (map-get? slate-options { slate-id: slate-id, option-id: option-id })
)

;; Get a user's vote on a slate
(define-read-only (get-user-vote (slate-id uint) (voter principal))
  (map-get? slate-votes { slate-id: slate-id, voter: voter })
)

;; Check membership
(define-read-only (get-membership (group-id uint) (member principal))
  (map-get? group-members { group-id: group-id, member: member })
)

;; Check if a principal is a member
(define-read-only (check-is-member (group-id uint) (who principal))
  (is-group-member group-id who)
)

;; Check if a principal is an admin
(define-read-only (check-is-admin (group-id uint) (who principal))
  (is-group-admin group-id who)
)

;; Get platform stats
(define-read-only (get-stats)
  {
    total-events: (var-get total-events-created),
    total-groups: (var-get total-groups-created),
    next-event-id: (var-get next-event-id),
    next-group-id: (var-get next-group-id),
    next-slate-id: (var-get next-slate-id)
  }
)
