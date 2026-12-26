import 'command.dart';

/// Öneriye yazıyla verilen kısa cevap.
enum Reply { yes, no, undo }

/// Sırasıyla: evet | hayır | geri al. Yazı [foldText] ile sadeleşir.
const Map<String, String> _replies = {
  'en': 'yes,yep,yeah,ok,okay,sure,confirm,confirmed,approve,approved,do it,go ahead,save,save it|no,nope,cancel,don\'t,do not|undo,take it back',
  'tr': 'evet,onay,onayla,onaylıyorum,onayladım,onaylarım,tamam,tamamdır,olur,ok,okey,yap,kaydet,ekle,yaz,evet onaylıyorum,tamam onaylıyorum,evet yap,evet ekle,evet kaydet|hayır,vazgeç,vazgeçtim,iptal,istemiyorum,olmaz,yapma|geri al,geri alalım,geri alır mısın',
  'de': 'ja,jawohl,ok,okay,bestätigen,bestätige,bestätigt,mach das,speichern,einverstanden|nein,abbrechen,nicht|rückgängig,rückgängig machen',
  'es': 'sí,si,ok,vale,confirmo,confirmar,confirmado,hazlo,guardar,guárdalo,de acuerdo|no,cancelar,cancela|deshacer,deshazlo',
  'pt': 'sim,ok,confirmo,confirmar,confirmado,pode,faça,salvar,certo|não,cancelar,cancela|desfazer,desfaz',
  'fr': 'oui,ok,d\'accord,je confirme,confirmer,confirme,vas-y,enregistrer|non,laisse|annuler,annule',
  'it': 'sì,si,ok,va bene,confermo,conferma,confermare,fallo,salva,d\'accordo|no,lascia|annulla,annullare',
  'nl': 'ja,ok,oké,akkoord,bevestig,bevestigen,doe maar,opslaan|nee,annuleren,niet doen|ongedaan maken,maak ongedaan',
  'sv': 'ja,ok,okej,bekräfta,bekräftar,jag bekräftar,gör det,spara|nej,avbryt|ångra',
  'hr': 'da,ok,može,potvrđujem,potvrdi,potvrda,napravi,spremi,u redu|ne,odustani,odustajem|poništi,vrati',
  'el': 'ναι,ok,οκ,εντάξει,επιβεβαιώνω,επιβεβαίωση,κάντο,αποθήκευση|όχι,ακύρωση|αναίρεση',
  'bg': 'да,ok,ок,добре,потвърждавам,потвърди,направи го,запази|не,отказ|отмени,върни',
  'ja': 'はい,うん,ok,お願いします,お願い,確認,確定,保存,いいです,いいよ|いいえ,キャンセル,やめる,やめて|元に戻す,元に戻して,取り消し',
  'ko': '네,예,응,ok,좋아,좋아요,확인,승인,해줘,저장|아니요,아니,취소|되돌리기,되돌려,되돌려줘',
  'ar': 'نعم,اي,ايوه,موافق,اوافق,أوافق,أؤكد,تأكيد,تمام,حسنا,احفظ|لا,الغاء,إلغاء|تراجع',
};

String _bare(String s) => foldText(s)
    .replaceAll(RegExp(r'[^\p{L}\p{M}\p{N}]+', unicode: true), ' ')
    .trim();

/// Yalnızca mesajın tamamı onay, ret ya da geri alma ise; yoksa null.
Reply? readReply(String text, String lang) {
  final t = _bare(text);
  if (t.isEmpty || t.length > 40) return null;
  for (final x in {lang, 'en'}) {
    final groups = _replies[x]?.split('|') ?? const [];
    for (final (i, g) in groups.indexed) {
      if (g.split(',').any((w) => _bare(w) == t)) return Reply.values[i];
    }
  }
  return null;
}
