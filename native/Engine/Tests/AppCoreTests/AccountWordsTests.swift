import XCTest
@testable import AppCore

/* What the account says when the server turns a request down: our words for the answers we know,
   one plain line with the status for the rest, and never the server's own text. */
final class AccountWordsTests: XCTestCase {
    func testSignIn() {
        XCTAssertEqual(AccountWords.auth(status: 400, code: "invalid_credentials", said: "Invalid login credentials", doing: .signIn), "That email and password don't match.")
        XCTAssertEqual(AccountWords.auth(status: 400, code: nil, said: "Invalid login credentials", doing: .signIn), "That email and password don't match.")   // older servers send no code
        XCTAssertEqual(AccountWords.auth(status: 400, code: "email_not_confirmed", said: nil, doing: .signIn), "Confirm your account from the email, then sign in.")
        XCTAssertEqual(AccountWords.auth(status: 400, code: "invalid_credentials", said: nil, doing: .checkPassword), "That is not your current password.")
        XCTAssertEqual(AccountWords.auth(status: 429, code: nil, said: nil, doing: .signIn), "Too many tries. Wait a minute, then try again.")
        XCTAssertEqual(AccountWords.auth(status: 400, code: "over_email_send_rate_limit", said: nil, doing: .recover), "Too many tries. Wait a minute, then try again.")
        XCTAssertEqual(AccountWords.auth(status: 400, code: "validation_failed", said: "Unable to validate email address: invalid format", doing: .signIn), "That email address does not look right.")
    }

    func testSignUpDoesNotSayWhoHasAnAccount() {
        let taken = AccountWords.auth(status: 422, code: "user_already_exists", said: "User already registered", doing: .signUp)
        let other = AccountWords.auth(status: 422, code: "something_new", said: "made-up reason", doing: .signUp)
        XCTAssertEqual(taken, other)
        XCTAssertEqual(taken, "Could not create that account. If you already have one, sign in instead. (422)")
        XCTAssertEqual(AccountWords.auth(status: 422, code: "weak_password", said: "Password should be at least 10 characters", doing: .signUp), "Choose a longer or stronger password.")
        XCTAssertEqual(AccountWords.auth(status: 422, code: "signup_disabled", said: nil, doing: .signUp), "New accounts are closed for now.")
    }

    func testNewPassword() {
        XCTAssertEqual(AccountWords.auth(status: 422, code: "same_password", said: nil, doing: .newPassword), "The new password is the same as the current one")
        XCTAssertEqual(AccountWords.auth(status: 422, code: "weak_password", said: nil, doing: .newPassword), "Choose a longer or stronger password.")
    }

    func testTheServersTextIsNeverShown() {
        let said = "duplicate key value violates unique constraint \"user_data_pkey\""
        for doing in [AccountWords.Doing.signIn, .signUp, .checkPassword, .newPassword, .recover, .refresh] {
            for status in [400, 401, 403, 404, 409, 422, 500, 503] {
                let t = AccountWords.auth(status: status, code: "made_up_code", said: said, doing: doing)
                XCTAssertFalse(t.contains("user_data") || t.contains("constraint") || t.contains("made_up"), t)
                XCTAssertTrue(t.contains("(\(status))"), t)
            }
        }
        XCTAssertEqual(AccountWords.auth(status: 500, code: "invalid_credentials", said: nil, doing: .signIn), "Could not reach your account. Try again. (500)")
        XCTAssertEqual(AccountWords.auth(status: 401, code: nil, said: nil, doing: .refresh), "Could not reach your account. Try again. (401)")
        XCTAssertEqual(AccountWords.rest(status: 409), "Could not reach your account. Try again. (409)")
        XCTAssertEqual(AccountWords.rest(status: 403), "Could not reach your account. Try again. (403)")
        XCTAssertEqual(AccountWords.rest(status: 429), "Too many tries. Wait a minute, then try again.")
    }
}
