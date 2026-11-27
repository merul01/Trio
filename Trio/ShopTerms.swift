import SwiftUI

struct ShopTerms: View {
    @Environment(\.dismiss) private var dismiss
    static let disclosure = "This shop uses trackpad force, finger and button position, and press duration only to authenticate you. Your profile stays on this Mac. These data are never used for marketing or personalization."

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Terms and Conditions")
                .font(.title.bold())
                .padding(24)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    section("Using the shop", "Form & Field is a local shopping trial. You can create an account, browse desk accessories, change quantities in your bag, and place a simulated order. The shop runs on this Mac. Use a sample email address, shipping details and a password created for this trial.")
                    section("Your account", "Your email address identifies your account. When you create it, the shop records your agreement to these terms and begins a sign-in profile for this account on this Mac. Keep your password private. Signing out ends the current shopping session.")
                    section("How authentication works", Self.disclosure + " On supported hardware, the shop samples the press on Create Account, Sign In and Place Order, from press to release. It compares the sample with your local profile to decide whether to request an additional verification code. An unfamiliar press that you confirm with a code can help the profile adjust over time.")
                    section("Additional verification", "A keyboard, a mouse or a trackpad may provide too little information for a comparison. You can continue with a one-time code. Each verification expires after five minutes and completes one request. During development, the verification screen shows the local test code. The test mailbox provides codes for local trials. No email is sent.")
                    section("Optional authentication trials", "In a local trial build, the Developer Mode switch shows pressure, click locations and verification results for practice and shopping submissions. Practice clicks stay outside your account profile. Turning Developer Mode off clears the in-memory recordings. You may separately choose to save a local calibration summary for a study of authentication tolerances across participants. That file contains a random study identifier, a sample count and a summary of pressure variation. It excludes your email, individual clicks and click locations. Saving and sharing are voluntary. The app never uploads this file.")
                    section("Prices and checkout", "Prices and order totals are displayed in US dollars. Review the items, quantities, delivery details and total before placing an order. You can return to your bag to make changes. Payment is simulated. No funds are collected and no products are shipped.")
                    section("Local records", "Your account and authentication profile are stored on this Mac between visits. Your bag and edits to your delivery details last for the current session. Choosing Save Delivery Address or Save Changes stores the address in your encrypted account on this Mac and prefills it on later checkouts. Placing an order uses the address currently entered. Closing a session or cancelling a verification request discards its active code. The shop does not send your click measurements to a retailer or advertising service.")
                }
                .padding(24)
            }
            Divider()
            HStack { Spacer(); Button("Done") { dismiss() }.keyboardShortcut(.defaultAction) }
                .padding(16)
        }
        .frame(width: 535, height: 505)
    }

    private func section(_ title: String, _ body: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.headline)
            Text(body).font(.body).textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
