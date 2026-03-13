;; LendScore - On-Chain Microloan Ratings System
;; Tracks borrower reliability and maintains credit scores for microloan participants

;; Error codes
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_BORROWER_NOT_FOUND (err u101))
(define-constant ERR_LOAN_NOT_FOUND (err u102))
(define-constant ERR_INVALID_AMOUNT (err u103))
(define-constant ERR_INVALID_TERM (err u104))
(define-constant ERR_LOAN_ALREADY_PAID (err u105))
(define-constant ERR_BORROWER_ALREADY_EXISTS (err u106))
(define-constant ERR_INSUFFICIENT_PAYMENT (err u107))
(define-constant ERR_LOAN_ALREADY_DEFAULTED (err u108))

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant MIN_CREDIT_SCORE u300)
(define-constant MAX_CREDIT_SCORE u850)
(define-constant BASE_CREDIT_SCORE u500)
(define-constant PAYMENT_HISTORY_BONUS u200)
(define-constant VOLUME_BONUS u150)
(define-constant MAX_DEFAULT_PENALTY u500)

;; Data variables
(define-data-var next-loan-id uint u1)
(define-data-var total-loans uint u0)
(define-data-var total-borrowers uint u0)

;; Borrower profile structure
(define-map borrowers
    principal
    {
        total-loans: uint,
        completed-loans: uint,
        defaulted-loans: uint,
        total-borrowed: uint,
        total-repaid: uint,
        on-time-payments: uint,
        late-payments: uint,
        registration-block: uint,
        last-activity-block: uint,
        is-active: bool
    }
)

;; Loan record structure
(define-map loans
    uint
    {
        borrower: principal,
        lender: principal,
        principal-amount: uint,
        interest-rate: uint,
        term-blocks: uint,
        issue-block: uint,
        due-block: uint,
        total-amount-due: uint,
        amount-paid: uint,
        is-paid: bool,
        is-defaulted: bool,
        payment-count: uint
    }
)

;; Payment history structure
(define-map payments
    {loan-id: uint, payment-id: uint}
    {
        amount: uint,
        payment-block: uint,
        is-late: bool,
        remaining-balance: uint
    }
)

;; Loan payment counter
(define-map loan-payment-count uint uint)

;; Register a new borrower
(define-public (register-borrower)
    (let (
        (caller tx-sender)
        (existing-borrower (map-get? borrowers caller))
    )
        (if (is-some existing-borrower)
            ERR_BORROWER_ALREADY_EXISTS
            (begin
                (map-set borrowers caller {
                    total-loans: u0,
                    completed-loans: u0,
                    defaulted-loans: u0,
                    total-borrowed: u0,
                    total-repaid: u0,
                    on-time-payments: u0,
                    late-payments: u0,
                    registration-block: stacks-block-height,
                    last-activity-block: stacks-block-height,
                    is-active: true
                })
                (var-set total-borrowers (+ (var-get total-borrowers) u1))
                (ok true)
            )
        )
    )
)

;; Issue a new loan
(define-public (issue-loan (borrower principal) (principal-amount uint) (term-blocks uint))
    (let (
        (loan-id (var-get next-loan-id))
        (caller tx-sender)
        (interest-rate u10) ;; 10% interest rate
        (total-amount-due (+ principal-amount (/ (* principal-amount interest-rate) u100)))
        (due-block (+ stacks-block-height term-blocks))
        (borrower-profile (map-get? borrowers borrower))
    )
        (asserts! (> principal-amount u0) ERR_INVALID_AMOUNT)
        (asserts! (> term-blocks u0) ERR_INVALID_TERM)
        
        ;; Create borrower profile if doesn't exist
        (if (is-none borrower-profile)
            (unwrap! (register-borrower-for borrower) (err u999))
            true
        )
        
        ;; Create loan record
        (map-set loans loan-id {
            borrower: borrower,
            lender: caller,
            principal-amount: principal-amount,
            interest-rate: interest-rate,
            term-blocks: term-blocks,
            issue-block: stacks-block-height,
            due-block: due-block,
            total-amount-due: total-amount-due,
            amount-paid: u0,
            is-paid: false,
            is-defaulted: false,
            payment-count: u0
        })
        
        ;; Initialize payment counter for this loan
        (map-set loan-payment-count loan-id u0)
        
        ;; Update borrower stats
        (update-borrower-loan-stats borrower principal-amount)
        
        ;; Increment counters
        (var-set next-loan-id (+ loan-id u1))
        (var-set total-loans (+ (var-get total-loans) u1))
        
        (ok loan-id)
    )
)

;; Make a payment on a loan
(define-public (make-payment (loan-id uint) (payment-amount uint))
    (let (
        (loan (unwrap! (map-get? loans loan-id) ERR_LOAN_NOT_FOUND))
        (caller tx-sender)
        (payment-id (+ (default-to u0 (map-get? loan-payment-count loan-id)) u1))
        (current-paid (get amount-paid loan))
        (new-amount-paid (+ current-paid payment-amount))
        (remaining-balance (- (get total-amount-due loan) new-amount-paid))
        (is-late (> stacks-block-height (get due-block loan)))
        (is-fully-paid (>= new-amount-paid (get total-amount-due loan)))
    )
        (asserts! (> payment-amount u0) ERR_INVALID_AMOUNT)
        (asserts! (not (get is-paid loan)) ERR_LOAN_ALREADY_PAID)
        (asserts! (not (get is-defaulted loan)) ERR_LOAN_ALREADY_DEFAULTED)
        
        ;; Record payment
        (map-set payments {loan-id: loan-id, payment-id: payment-id} {
            amount: payment-amount,
            payment-block: stacks-block-height,
            is-late: is-late,
            remaining-balance: remaining-balance
        })
        
        ;; Update loan payment counter
        (map-set loan-payment-count loan-id payment-id)
        
        ;; Update loan record
        (map-set loans loan-id (merge loan {
            amount-paid: new-amount-paid,
            is-paid: is-fully-paid,
            payment-count: payment-id
        }))
        
        ;; Update borrower payment stats
        (update-borrower-payment-stats (get borrower loan) payment-amount is-late is-fully-paid)
        
        (ok {
            payment-id: payment-id,
            remaining-balance: remaining-balance,
            is-fully-paid: is-fully-paid
        })
    )
)

;; Mark a loan as defaulted
(define-public (mark-default (loan-id uint))
    (let (
        (loan (unwrap! (map-get? loans loan-id) ERR_LOAN_NOT_FOUND))
        (caller tx-sender)
    )
        ;; Only lender or contract owner can mark default
        (asserts! (or (is-eq caller (get lender loan)) (is-eq caller CONTRACT_OWNER)) ERR_UNAUTHORIZED)
        (asserts! (not (get is-paid loan)) ERR_LOAN_ALREADY_PAID)
        (asserts! (not (get is-defaulted loan)) ERR_LOAN_ALREADY_DEFAULTED)
        
        ;; Mark loan as defaulted
        (map-set loans loan-id (merge loan {
            is-defaulted: true
        }))
        
        ;; Update borrower default stats
        (update-borrower-default-stats (get borrower loan))
        
        (ok true)
    )
)

;; Helper function to register borrower for someone else (used internally)
(define-private (register-borrower-for (borrower principal))
    (begin
        (map-set borrowers borrower {
            total-loans: u0,
            completed-loans: u0,
            defaulted-loans: u0,
            total-borrowed: u0,
            total-repaid: u0,
            on-time-payments: u0,
            late-payments: u0,
            registration-block: stacks-block-height,
            last-activity-block: stacks-block-height,
            is-active: true
        })
        (var-set total-borrowers (+ (var-get total-borrowers) u1))
        (ok true)
    )
)

;; Update borrower stats when a loan is issued
(define-private (update-borrower-loan-stats (borrower principal) (amount uint))
    (let (
        (profile (unwrap-panic (map-get? borrowers borrower)))
    )
        (map-set borrowers borrower (merge profile {
            total-loans: (+ (get total-loans profile) u1),
            total-borrowed: (+ (get total-borrowed profile) amount),
            last-activity-block: stacks-block-height
        }))
        true
    )
)

;; Update borrower stats when a payment is made
(define-private (update-borrower-payment-stats (borrower principal) (payment-amount uint) (is-late bool) (is-complete bool))
    (let (
        (profile (unwrap-panic (map-get? borrowers borrower)))
    )
        (map-set borrowers borrower (merge profile {
            total-repaid: (+ (get total-repaid profile) payment-amount),
            on-time-payments: (if is-late (get on-time-payments profile) (+ (get on-time-payments profile) u1)),
            late-payments: (if is-late (+ (get late-payments profile) u1) (get late-payments profile)),
            completed-loans: (if is-complete (+ (get completed-loans profile) u1) (get completed-loans profile)),
            last-activity-block: stacks-block-height
        }))
        true
    )
)

;; Update borrower stats when a loan defaults
(define-private (update-borrower-default-stats (borrower principal))
    (let (
        (profile (unwrap-panic (map-get? borrowers borrower)))
    )
        (map-set borrowers borrower (merge profile {
            defaulted-loans: (+ (get defaulted-loans profile) u1),
            last-activity-block: stacks-block-height
        }))
        true
    )
)

;; Calculate credit score for a borrower
(define-read-only (get-credit-score (borrower principal))
    (let (
        (profile (unwrap! (map-get? borrowers borrower) ERR_BORROWER_NOT_FOUND))
        (borrower-total-loans (get total-loans profile))
        (borrower-completed-loans (get completed-loans profile))
        (borrower-defaulted-loans (get defaulted-loans profile))
        (borrower-on-time-payments (get on-time-payments profile))
        (borrower-late-payments (get late-payments profile))
        (borrower-total-payments (+ borrower-on-time-payments borrower-late-payments))
    )
        (if (is-eq borrower-total-loans u0)
            (ok BASE_CREDIT_SCORE)
            (let (
                (base-score BASE_CREDIT_SCORE)
                
                ;; Payment history bonus (0-200 points)
                (payment-history-score 
                    (if (is-eq borrower-total-payments u0) 
                        u0 
                        (/ (* borrower-on-time-payments PAYMENT_HISTORY_BONUS) borrower-total-payments)
                    )
                )
                
                ;; Volume bonus based on completed loans (0-150 points)
                (volume-score 
                    (if (> borrower-completed-loans u10) 
                        VOLUME_BONUS 
                        (/ (* borrower-completed-loans VOLUME_BONUS) u10)
                    )
                )
                
                ;; Default penalty (0-500 points)
                (default-penalty 
                    (if (is-eq borrower-total-loans u0) 
                        u0 
                        (/ (* borrower-defaulted-loans MAX_DEFAULT_PENALTY) borrower-total-loans)
                    )
                )
                
                (calculated-score (+ (+ base-score payment-history-score) volume-score))
                (final-score (if (> default-penalty calculated-score) 
                               MIN_CREDIT_SCORE 
                               (- calculated-score default-penalty)))
            )
                (ok (if (> final-score MAX_CREDIT_SCORE) MAX_CREDIT_SCORE final-score))
            )
        )
    )
)

;; Get borrower profile
(define-read-only (get-borrower-profile (borrower principal))
    (map-get? borrowers borrower)
)

;; Get loan details
(define-read-only (get-loan-details (loan-id uint))
    (map-get? loans loan-id)
)

;; Get payment details
(define-read-only (get-payment-details (loan-id uint) (payment-id uint))
    (map-get? payments {loan-id: loan-id, payment-id: payment-id})
)

;; Get total number of loans
(define-read-only (get-total-loans)
    (var-get total-loans)
)

;; Get total number of borrowers
(define-read-only (get-total-borrowers)
    (var-get total-borrowers)
)

;; Get next loan ID
(define-read-only (get-next-loan-id)
    (var-get next-loan-id)
)

;; Check if borrower exists
(define-read-only (is-registered-borrower (borrower principal))
    (is-some (map-get? borrowers borrower))
)

;; Get borrower's active loans count
(define-read-only (get-active-loans-count (borrower principal))
    (let (
        (profile (map-get? borrowers borrower))
    )
        (match profile
            some-profile (- (- (get total-loans some-profile) (get completed-loans some-profile)) (get defaulted-loans some-profile))
            u0
        )
    )
)

;; Get system statistics
(define-read-only (get-system-stats)
    {
        total-loans: (var-get total-loans),
        total-borrowers: (var-get total-borrowers),
        next-loan-id: (var-get next-loan-id)
    }
)
