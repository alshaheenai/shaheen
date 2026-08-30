# جدولة الشاهين عبر systemd timers

بديل `/etc/cron.d/shaheen`، يحلّ عطل التوقيت الموصوف في [`docs/RESTART.md`](../../docs/RESTART.md) §٦-ج.

## لماذا لا cron

`cron` في أوبونتو (`3.0pl1`) **لا يدعم `CRON_TZ`** — لا ذكر له في `man 5 crontab`. فسطر `CRON_TZ=Asia/Riyadh` في ملف الكرون القديم كان مُتجاهَلاً بصمت، والمهام كانت تنطلق بتوقيت السيرفر (`Europe/Berlin`): متأخرة ساعة صيفاً وساعتين شتاءً.

وcron يقرأ الأوقات **بتوقيت السيرفر المحلي، لا UTC**. لذلك كتابة `0 18 * * *` (كما اقترحت نسخة سابقة من `RESTART.md`) لا تعطي ٢١:٠٠ بالرياض بل ١٩:٠٠ — أي تجعل الخلل أسوأ لا أفضل.

والحل الآخر، `timedatectl set-timezone Asia/Riyadh`، **مرفوض**: السيرفر يستضيف ستة عشر مشروعاً آخر، وتغيير توقيته يزحزح جدولة كل منها.

## لماذا systemd timers

`OnCalendar` يقبل منطقة زمنية صراحةً، ويعيد الحساب عند كل تحوّل توقيت صيفي وحده:

```
*-*-* 21:00:00 Asia/Riyadh
  → صيفاً: 20:00 CEST = 18:00 UTC
  → شتاءً: 19:00 CET  = 18:00 UTC     ← نفس اللحظة، بلا أي تدخّل
```

تحقّق بنفسك بلا تركيب شيء:

```bash
systemd-analyze calendar '*-*-* 21:00:00 Asia/Riyadh'
systemd-analyze calendar --base-time='2027-01-15 00:00' '*-*-* 21:00:00 Asia/Riyadh'
```

## الملفات

| الملف | الدور |
|---|---|
| `shaheen-job.sh` | يطلق مساراً واحداً؛ يقرأ `INGEST_SECRET` من `.env` تماماً كما كان يفعل سطر الكرون |
| `shaheen@.service` | وحدة قالبية — `%i` هو اسم المسار |
| `shaheen-{ingest,build-issue,send-review,publish}.timer` | المواقيت الأربعة بتوقيت الرياض |

المواقيت: جمع `21:00` · بناء `21:15` · مراجعة `21:45` · نشر `07:00` — **كلها بتوقيت الرياض**، وهي نفس المواقيت المقصودة في `infra/crontab.example`.

## التركيب

> ⚠️ هذا يستأنف الإنفاق على OpenRouter وResend. لا تركّبه إلا وأنت عائد للعمل فعلاً، وبعد قراءة `docs/RESTART.md` كاملة.

```bash
sudo install -m 755 -o root -g root infra/systemd/shaheen-job.sh /usr/local/sbin/shaheen-job.sh
sudo install -m 644 -o root -g root infra/systemd/shaheen@.service /etc/systemd/system/
sudo install -m 644 -o root -g root infra/systemd/*.timer /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now shaheen-ingest.timer shaheen-build-issue.timer \
                            shaheen-send-review.timer shaheen-publish.timer
```

**تأكد أن الكرون القديم غير مركّب في الوقت نفسه** — وإلا انطلقت كل مهمة مرتين:

```bash
ls /etc/cron.d/ | grep -c shaheen        # يجب: 0
```

## التحقق

```bash
systemctl list-timers 'shaheen-*' --all      # NEXT بتوقيت السيرفر = الوقت المقصود بالرياض
journalctl -u 'shaheen@*' --since today      # المخرجات (بديل /var/log/shaheen-cron.log)
sudo systemctl start shaheen@ingest.service  # تشغيل يدوي للاختبار
```

## الإيقاف المؤقّت

يعوّض خطوة «انقل ملف الكرون» في [`docs/SHUTDOWN-PLAN.md`](../../docs/SHUTDOWN-PLAN.md):

```bash
sudo systemctl disable --now shaheen-ingest.timer shaheen-build-issue.timer \
                             shaheen-send-review.timer shaheen-publish.timer
```

## التراجع إلى cron

الملف الأصلي محفوظ في `/root/shaheen-cron.disabled` على السيرفر (ونسخة منه في `infra/crontab.example`). لإرجاعه: عطّل المؤقتات أعلاه، ثم `sudo mv /root/shaheen-cron.disabled /etc/cron.d/shaheen`. **لكن خلل التوقيت سيعود معه.**
