/// Танзимоти пайваст. Калиди publishable — кушода аст (бехатарӣ дар сервер бо RLS).
class AppConfig {
  static const supabaseUrl = 'https://bnxsopvnvvaznaxgloua.supabase.co';
  static const supabaseKey = 'sb_publishable_86mGSTWp2xnSCRnU2Iznlg_PqxNBRD6';
  static const authRedirect = 'tj.shuman.app://login-callback';
  static const brand = 'SHUMAN';
  static const currency = 'смн';
  static const maxQty = 5;
  static const version = String.fromEnvironment('APP_VERSION', defaultValue: '3.1.0'); // CI: --dart-define
}
