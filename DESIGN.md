# How Trio verifies a shopper

Trio is a native macOS shop that uses the shopper’s ordinary button press during account creation, sign-in and checkout. The shop simulates orders and delivery. Accounts and verification run on the Mac.

## From enrollment to checkout

```mermaid
flowchart TD
    new["New shopper"] --> enroll["Enter email and password, accept terms,<br/>then press Create Account"]
    enroll --> account["Create encrypted account<br/>and enter the shop"]
    returning["Returning shopper"] --> login["Enter email and password,<br/>then press Sign In"]
    login --> verify["Check password, then verify the press"]
    verify -->|Authorized| shop["Browse the collection and add to bag"]
    account --> shop
    shop --> order["Enter delivery address<br/>and press Place Order"]
    order --> checkout["Verify the checkout press"]
    checkout -->|Authorized| receipt["Show the simulated order receipt"]
```

The local matcher can use a complete signup press for initial enrollment. A shopper can still create an account with a keyboard or an incomplete press. A later complete, code-verified press can establish that account’s profile. At sign-in, an incorrect password stops the request before click verification. A shopper may explicitly save a delivery address for future orders.

## What happens when the shopper presses a button

For pointer input, Trio measures elapsed time from button-down and submits only after release inside the button. The graph can include a pressure event that AppKit reported just before button-down. For a tracked finger, it also waits for lift. Releasing outside the button cancels the action. A complete sample records physical finger position on the trackpad, pointer position within the button, peak first-stage pressure and hold duration. [Open the verification diagram as a standalone image](Design/Verification.svg)

```mermaid
flowchart TD
    action["Sign-in or checkout submission"] --> usable{"Usable sample?"}
    usable -->|Yes| match{"Local match?"}
    usable -->|No| code["Request a verification code"]
    match -->|No| code
    match -->|Yes| learn["Update profile if eligible"]
    code -->|Valid code and usable sample| learn
    code -->|Valid code without sample| finish["Complete the requested action"]
    learn --> finish
```

Keyboard and accessibility activation supply no physical sample. An incomplete or ambiguous measurement also takes the code path. A rejected or expired code leaves the action pending, and cancelling the challenge ends the attempt. The private matcher can learn from a complete sample after it accepts the press or the shopper verifies the code. A build without the matcher uses a code for every sign-in and checkout. Codes are simulated locally, including the test mailbox.

## Account data and Developer Mode

```mermaid
flowchart TD
    button["Native button"] -->|Sample when available| auth["Trio account verification"]
    auth <-->|Compare or update| privateSDK["Optional private matcher<br/>installed on the owner’s Mac"]
    auth <-->|Unlock and save| disk[("Encrypted profile per account<br/>in local Application Support")]
    button -.->|Developer Mode enabled| inspector["In-memory click inspector"]
    inspector --> details["Force graph, position maps<br/>and session comparisons"]
```

Each account has its own salt. Trio derives a key from the supplied password and uses AES-GCM to protect the profile, including the terms record, optional saved address and any enrolled matcher state. Signing out clears the session key. The public app owns capture, code verification and storage. The optional matcher runs locally and supplies its comparison result and any profile update.

Debug and local trial builds open in shopping mode. Turning on **Developer Mode** shows the force graph and exposes **See Details** for the trackpad and button maps. **Try a click** exercises the sensor independently of enrollment. Turning Developer Mode off clears the displayed traces. In a matcher-enabled build, a signed-in shopper with enough usable presses can choose **Development → Save Calibration Summary…**. The local export contains a random study ID, a sample count and aggregate pressure variation. Sharing it with a researcher is a separate choice.
