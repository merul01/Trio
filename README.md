# Trio

<img align="right" width="88" height="88" src="Design/TrioIcon.svg" alt="Trio app icon">

Trio explores whether the click a shopper already makes can help verify who is signing in or placing an order. On a Mac with a Force Touch trackpad, two people can press the same on-screen button while touching different parts of the trackpad, applying different pressure, or holding for different lengths of time. The idea is to learn one shopper’s usual press and ask for a code when a new press is unfamiliar. The shopper never has to memorize or repeat a secret gesture.

This individual HCI project runs as a native Mac shop. **Create Account**, **Sign In** and **Place Order** let you try the same idea at enrollment, on a return visit and at checkout. Extending it to other merchants or websites is a future integration.

## How verification works

1. **Enroll.** The shopper chooses an email and password, accepts the terms, and clicks **Create Account**. A usable press can establish the first reference for that account. Trio completes a pointer submission after release and waits for a tracked finger to lift.
2. **Recognize a returning shopper.** After the password check, the owner’s build compares the press against the enrolled profile. It uses finger position on the physical trackpad, pointer position within the button, peak first-stage pressure and press duration. Pressure is recorded on a continuous scale. Each account develops its own range.
3. **Ask when uncertain.** An unfamiliar press, incomplete reading or keyboard submission triggers a verification code. After successful verification, an eligible press can update the profile. At checkout the same check happens before Trio issues a simulated receipt.

The account profile is encrypted on this Mac. Click measurements are used only for authentication and its optional local trials. They are never used for marketing or personalization. The public source builds with code verification. The owner’s local build also includes the private matcher.

## See it in action

Open the Debug or local-trial **Trio.app** and turn on **Developer Mode** at the top of the sign-in window. Press and release **Try a click** once lightly and once more firmly. **See Details** lets you compare the pressure curves over time and locate each press on two separate maps of the physical trackpad and the on-screen button. Practice clicks leave your account profile untouched.

To try the shopper flow, create a test account, add an item to the bag and check out with a fictional address. Choose **Save Delivery Address** to prefill that account’s next order. Sign out and sign back in to test a returning click. The local trial uses `123456` when prompted. Codes stay on the Mac, and payment and delivery are simulated. The minimum deployment target is macOS 26.1. [Build instructions, supported inputs and tested configurations](RUNNING.md) · [Design diagrams](DESIGN.md)

## Could Trio flag an automated checkout?

A software agent can click a precise on-screen location. That tells the shop where the pointer landed. A Force Touch trackpad can separately report where a finger touched its surface and how pressure changed. Trio uses those extra measurements to decide whether an enrolled account needs another check. A shopper using a mouse or keyboard can also produce no usable force reading. A code request alone establishes neither automation nor intent. [OSWorld computer-use research](https://osworld-v1.xlang.ai/) · [Apple’s touch coordinates](https://developer.apple.com/documentation/appkit/nstouch/normalizedposition) · [Apple’s pressure readings](https://developer.apple.com/documentation/appkit/nsevent/pressure)

There is evidence that **how** someone operates a pointer can carry information. Acien and colleagues reported 93% average accuracy distinguishing human from synthetic mouse movements on their benchmark. Each observation was a cursor trajectory between clicks. The study did not measure pressure during a single Mac click. [BeCAPTCHA-Mouse, *Pattern Recognition* (2022)](https://biometrics.eps.uam.es/fierrez/files/2022_PR_BeCAPTCHA-Mouse_Acien.pdf)

For a limited-stock sale, Trio can demonstrate an extra verification step on an unusual checkout. Its ability to distinguish automated orders from genuine shoppers remains unmeasured. A validation study would compare returning shoppers, other people and labeled automated sessions, report how often each group passes or receives a challenge, and test whether pressure adds value beyond timing and location alone.
