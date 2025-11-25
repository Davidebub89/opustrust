Opus Trust (Clarity Smart Contract)

Opus Trust is a secure, innovative escrow smart contract built for the Stacks (STX) blockchain. It is designed to solve a specific problem in the freelance/gig economy: the "Ghosting Client."

💡 The Innovation: AWOL Protection

Traditional escrow contracts often lock funds indefinitely if a buyer refuses to sign off on work. Opus Trust introduces an Auto-Release Mechanism.

If a freelancer submits work and the buyer does not approve or reject it within the AWOL-WINDOW (set to 720 blocks, approx 5 days), the freelancer can trigger claim-abandoned to release the payment automatically. This ensures that silence equals acceptance.

Contract Workflow

Creation: Buyer calls create-gig with the Seller's principal and locks STX in the contract.

Work: Seller performs off-chain work.

Submission: Seller calls submit-work. The state changes to SUBMITTED (2).

Resolution:

Happy Path: Buyer calls approve-work. Funds are sent to Seller.

Refund Path: If Seller never submits, Buyer calls cancel-gig to retrieve funds.

AWOL Path: If Buyer ignores the submission for 5 days, Seller calls claim-abandoned to force payment.

Error Codes

Error Code

Meaning

u100

Not Authorized: You are not the correct party for this action.

u101

Gig Not Found: The Gig ID provided does not exist.

u102

Wrong State: You are trying to perform an action invalid for the current state (e.g., cancelling after work is submitted).

u103

Deadline Not Met: Generic deadline error.

u104

Insufficient Funds: You are trying to lock 0 STX.

u105

Same Parties: Buyer and Seller cannot be the same address.

u106

Review Period Active: Seller cannot force-claim funds yet; the Buyer still has time to review
