using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;
using UcusTakip.Data;
using UcusTakip.Data.Entities;
using UcusTakip.Web.Services;

var builder = WebApplication.CreateBuilder(args);

// Add services to the container.
builder.Services.AddControllersWithViews();

var apiBaseUrl = builder.Configuration["ApiBaseUrl"]
    ?? throw new InvalidOperationException("ApiBaseUrl ayarı bulunamadı (appsettings.json).");
builder.Services.AddHttpClient<FlightApiClient>(client =>
{
    client.BaseAddress = new Uri(apiBaseUrl);
    client.Timeout = TimeSpan.FromSeconds(10);
});

// Canlı harita: tarayıcı yerine sunucu API'yi çağırır (CORS gerekmez). API'de ADSB.lol çağrısı 10 sn'ye kadar sürebilir.
builder.Services.AddHttpClient<AircraftApiClient>(client =>
{
    client.BaseAddress = new Uri(apiBaseUrl);
    client.Timeout = TimeSpan.FromSeconds(15);
});

// Çerez tabanlı Identity girişi (api ile aynı veritabanı).
// Bağlantı dizesi User Secrets'tan (ConnectionStrings:Default) okunur; dosyaya yazılmaz.
var connectionString = builder.Configuration.GetConnectionString("Default");
builder.Services.AddDbContext<AppDbContext>(options =>
    options.UseNpgsql(connectionString, npgsql => npgsql.MigrationsAssembly("UcusTakip.Data")));

builder.Services.AddIdentity<ApplicationUser, IdentityRole<int>>(IdentitySetup.Configure)
    .AddErrorDescriber<TurkishIdentityErrorDescriber>()
    .AddEntityFrameworkStores<AppDbContext>();

// Kişisel uçuş listesi: api ile aynı servis, doğrudan veritabanı (HTTP çağrısı yok).
builder.Services.AddUserFlights();

// Fiyat alarmları ve bildirimler: api ile aynı servisler, doğrudan veritabanı. Alarm kontrolü burada yalnızca
// yönetici sayfasındaki düğmeyle çalışır; günlük arka plan görevi api'dedir.
builder.Services.AddPriceAlerts();
builder.Services.AddAlertChecks(builder.Configuration["Alerts:Provider"],
    builder.Configuration.GetValue<double?>("Alerts:IntervalHours"),
    builder.Configuration.GetValue<double?>("Flights:CacheHours"));

builder.Services.ConfigureApplicationCookie(options =>
{
    options.LoginPath = "/Account/Login";
    options.LogoutPath = "/Account/Logout";
    options.AccessDeniedPath = "/Account/AccessDenied";
    options.ExpireTimeSpan = TimeSpan.FromHours(8);
    options.SlidingExpiration = true;
});

var app = builder.Build();

// Configure the HTTP request pipeline.
if (!app.Environment.IsDevelopment())
{
    app.UseExceptionHandler("/Home/Error");
    // The default HSTS value is 30 days. You may want to change this for production scenarios, see https://aka.ms/aspnetcore-hsts.
    app.UseHsts();
}

app.UseHttpsRedirection();
app.UseRouting();

app.UseAuthentication();
app.UseAuthorization();

app.MapStaticAssets();

app.MapControllerRoute(
    name: "default",
    pattern: "{controller=Home}/{action=Index}/{id?}")
    .WithStaticAssets();


app.Run();
