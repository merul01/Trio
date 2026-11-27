# Trio for macOS

Form & Field is the local shopping app for Trio’s sign-in and checkout trials. Build the **Trio** scheme in `Trio.xcodeproj` and choose **My Mac** as the destination. The deployment target is macOS 26.1. From a terminal in the repository, you can run:

```sh
xcodebuild -project Trio.xcodeproj -scheme Trio -configuration Debug -destination 'platform=macOS' -derivedDataPath /tmp/TrioShopBuild build
open '/tmp/TrioShopBuild/Build/Products/Debug/Form & Field.app'
```

## Try the shop

1. Create an account with a test email and a new password. Read and accept the terms.
2. Browse the collection and add an item to your bag. At checkout, enter a fictional delivery address and place the simulated order.
3. Select **Account → Sign Out** to try sign-in with the same account. Accounts persist across launches. Your bag lasts for the shopping session. Choose **Save Delivery Address** to prefill future checkouts for this account. You can edit the fields for one order or choose **Save Changes** to update the saved address.
4. When the app asks for a code in Debug or the local trial build, enter `123456`. The request expires in five minutes. Ordinary Release generates a fresh code in **Development → Open Test Mailbox** (⇧⌘M). Neither build sends email.

## Input and verification

The signup, sign-in and order buttons use the same native control. Each waits for pointer release before it submits. A complete Force Touch sample combines physical touch position, position within the button, peak first-stage pressure and press duration. Ambiguous or unavailable samples, including keyboard submissions, use the code flow at sign-in and checkout.

The public source build uses a one-time code for sign-in and checkout. The owner’s local build automatically uses the optional private matcher when its SDK is installed in the ignored `PrivateBuild/` directory. The app encrypts account profiles with a salted password-derived key and keeps them on this Mac. It simulates payments and delivery.

In Debug or a build compiled with `TRIO_LOCAL_TRIAL`, open **Development → Click Inspector**, enter the test account’s email, and start recording before pressing a signup, sign-in or checkout button. The first recorded press becomes a visual reference. Compare normalized pressure against elapsed time, and inspect the physical trackpad and button positions separately. The inspector keeps the reference and up to twelve recent presses in memory. Close it or choose Clear to discard the traces. Existing profiles contain no historical traces.

In a supervised hardware trial, a signed-in volunteer can choose **Development → Save Calibration Summary…** once sufficient usable presses are available. Saving creates a local JSON file containing a random study ID and aggregate pressure-variation measurements. Sharing is a separate choice. These summaries can inform future calibration across participants.
