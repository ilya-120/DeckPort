using System;
using System.IO;
using System.Threading;
using System.Windows.Forms;

namespace DeckPort
{
    internal static class Program
    {
        [STAThread]
        static int Main(string[] args)
        {
            bool test = args.Length==1 && args[0]=="--smoke";
            try
            {
                if (args.Length==1 && args[0]=="--self-test") { Checks.Run(); return 0; }
                using (var instance=new Mutex(true, @"Local\DeckPort.DDJ400", out var owns))
                {
                    if (!owns)
                    {
                        if (!test) MessageBox.Show("DeckPort уже запущен.", "DeckPort");
                        return 2;
                    }
                    Application.EnableVisualStyles();
                    Application.SetCompatibleTextRenderingDefault(false);
                    if (test) Application.SetUnhandledExceptionMode(UnhandledExceptionMode.ThrowException);
                    using (var main=new MainWindow(test))
                    using (var timeout=new System.Windows.Forms.Timer { Interval=45000 })
                    {
                        if (test)
                        {
                            timeout.Tick += (_, __) => main.TestFailure(new TimeoutException("Local WebView2 timed out."));
                            timeout.Start();
                        }
                        Application.Run(main);
                        return !test || main.Passed ? 0 : 1;
                    }
                }
            }
            catch (Exception ex)
            {
                if (args.Length>0) Checks.Log(ex.ToString());
                else MessageBox.Show("Ошибка запуска DeckPort. Проверьте установку WebView2 и файлов приложения.\n"+ex.Message, "DeckPort");
                return 1;
            }
        }
    }
}
