
#[cfg(test)]
mod hidden_probe {
    use super::*;

    #[test]
    fn hidden_batch_site_forms() {
        let batch = Site::Receipt {
            receiver: Some("v.near".parse().unwrap()),
            method: Some("on_keep,noop".into()),
            op: Some("Put".into()),
        };
        for at in ["v.near::on_keep,noop", "v.near::on_keep", "v.near::noop", "Put"] {
            assert!(site_is(&batch, at), "{at}");
        }
        for at in ["v.near::on_keep,", "v.near::on_ke", "w.near::noop", "on_keep"] {
            assert!(!site_is(&batch, at), "{at}");
        }
    }
}
