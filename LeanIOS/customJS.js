// Popup/navigation policy is owned by WKUIDelegate and WKNavigationDelegate.
// Do not replace window.open, cancel page clicks, or delete elements by name:
// interstitials need their real completion/close handlers to run.
