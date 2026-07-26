import Foundation
import TestLensCore

enum SampleTestRun {
    static func make() -> TestRun {
        TestRun(
            id: "sample-run",
            name: "Storefront Release Candidate",
            sourceName: "SyntheticStorefront.xcresult",
            status: .failed,
            startedAt: Date().addingTimeInterval(-78.4),
            finishedAt: Date(),
            duration: 78.4,
            environment: TestEnvironment(
                summary: "CI test plan on iPhone 17 Pro",
                deviceName: "iPhone 17 Pro",
                modelName: "iPhone 17 Pro",
                platform: "iOS Simulator",
                osVersion: "26.0",
                architecture: "arm64",
                configurationName: "Release"
            ),
            suites: [
                TestSuite(
                    id: "sample-unit-bundle",
                    name: "StorefrontTests",
                    suites: [
                        TestSuite(
                            id: "sample-cart-suite",
                            name: "CartPricingTests",
                            tests: [
                                TestCase(
                                    id: "sample-cart-total",
                                    name: "testTotalIncludesRegionalTax()",
                                    status: .passed,
                                    duration: 0.18,
                                    tags: ["pricing", "unit"]
                                ),
                                TestCase(
                                    id: "sample-promo",
                                    name: "testExpiredPromotionIsRejected()",
                                    status: .passed,
                                    duration: 0.09,
                                    tags: ["promotions", "unit"]
                                ),
                                TestCase(
                                    id: "sample-rounding",
                                    name: "testCurrencyRoundingUsesBankersRule()",
                                    status: .expectedFailure,
                                    duration: 0.04,
                                    tags: ["known-issue"]
                                )
                            ]
                        )
                    ]
                ),
                TestSuite(
                    id: "sample-ui-bundle",
                    name: "StorefrontUITests",
                    suites: [
                        TestSuite(
                            id: "sample-checkout-suite",
                            name: "CheckoutJourneyTests",
                            tests: [
                                TestCase(
                                    id: "sample-checkout",
                                    name: "testGuestCheckoutWithApplePay()",
                                    status: .failed,
                                    duration: 31.7,
                                    failure: TestFailure(
                                        message: "XCTAssertTrue failed — confirmation screen did not appear before the 10 second timeout.",
                                        sourceLocation: SourceLocation(
                                            filename: "CheckoutJourneyTests.swift",
                                            line: 146,
                                            column: 9
                                        )
                                    ),
                                    attachments: [
                                        TestAttachment(
                                            id: "sample-screenshot",
                                            name: "Checkout failure screenshot",
                                            details: "image/png",
                                            kind: .image,
                                            isAssociatedWithFailure: true
                                        ),
                                        TestAttachment(
                                            id: "sample-log",
                                            name: "Application console log",
                                            details: "text/plain",
                                            kind: .text,
                                            isAssociatedWithFailure: true
                                        )
                                    ],
                                    activities: [
                                        TestActivity(
                                            id: "sample-activity-checkout",
                                            title: "Complete guest checkout",
                                            children: [
                                                TestActivity(
                                                    id: "sample-activity-launch",
                                                    title: "Launch Storefront"
                                                ),
                                                TestActivity(
                                                    id: "sample-activity-add",
                                                    title: "Add Trail Backpack to cart"
                                                ),
                                                TestActivity(
                                                    id: "sample-activity-pay",
                                                    title: "Confirm Apple Pay sheet",
                                                    children: [
                                                        TestActivity(
                                                            id: "sample-activity-wait",
                                                            title: "Wait for confirmation screen",
                                                            isAssociatedWithFailure: true,
                                                            attachmentNames: [
                                                                "Checkout failure screenshot",
                                                                "Application console log"
                                                            ]
                                                        )
                                                    ]
                                                )
                                            ]
                                        )
                                    ],
                                    tags: ["checkout", "critical-path"]
                                ),
                                TestCase(
                                    id: "sample-search",
                                    name: "testSearchSuggestsMatchingProducts()",
                                    status: .passed,
                                    duration: 18.2,
                                    tags: ["search"]
                                ),
                                TestCase(
                                    id: "sample-account",
                                    name: "testSignedInUserCanSaveAddress()",
                                    status: .passed,
                                    duration: 20.4,
                                    tags: ["account"]
                                ),
                                TestCase(
                                    id: "sample-biometric",
                                    name: "testBiometricReauthentication()",
                                    status: .skipped,
                                    tags: ["requires-device"]
                                )
                            ]
                        )
                    ]
                )
            ]
        )
    }
}
