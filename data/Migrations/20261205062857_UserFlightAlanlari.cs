using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace UcusTakip.Data.Migrations
{
    /// <inheritdoc />
    public partial class UserFlightAlanlari : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<string>(
                name: "Airline",
                table: "UserFlights",
                type: "character varying(100)",
                maxLength: 100,
                nullable: false,
                defaultValue: "");

            migrationBuilder.AddColumn<DateTime>(
                name: "ArrivalTime",
                table: "UserFlights",
                type: "timestamp without time zone",
                nullable: false,
                defaultValue: new DateTime(1, 1, 1, 0, 0, 0, 0, DateTimeKind.Unspecified));

            migrationBuilder.AddColumn<string>(
                name: "Currency",
                table: "UserFlights",
                type: "character varying(3)",
                maxLength: 3,
                nullable: true);

            migrationBuilder.AddColumn<DateOnly>(
                name: "DepartureDate",
                table: "UserFlights",
                type: "date",
                nullable: false,
                defaultValue: new DateOnly(1, 1, 1));

            migrationBuilder.AddColumn<DateTime>(
                name: "DepartureTime",
                table: "UserFlights",
                type: "timestamp without time zone",
                nullable: false,
                defaultValue: new DateTime(1, 1, 1, 0, 0, 0, 0, DateTimeKind.Unspecified));

            migrationBuilder.AddColumn<string>(
                name: "FlightNumber",
                table: "UserFlights",
                type: "character varying(10)",
                maxLength: 10,
                nullable: false,
                defaultValue: "");

            migrationBuilder.AddColumn<decimal>(
                name: "Price",
                table: "UserFlights",
                type: "numeric(18,2)",
                precision: 18,
                scale: 2,
                nullable: true);

            // Tabloda eski satır varsa benzersiz indeks boş değerlerde çakışmasın.
            migrationBuilder.Sql("""
                UPDATE "UserFlights" AS uf
                SET "FlightNumber" = f."FlightNumber", "DepartureDate" = f."FlightDate"
                FROM "Flights" AS f
                WHERE f."Id" = uf."FlightId";
                """);

            migrationBuilder.CreateIndex(
                name: "IX_UserFlights_UserId_FlightNumber_DepartureDate",
                table: "UserFlights",
                columns: new[] { "UserId", "FlightNumber", "DepartureDate" },
                unique: true);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropIndex(
                name: "IX_UserFlights_UserId_FlightNumber_DepartureDate",
                table: "UserFlights");

            migrationBuilder.DropColumn(
                name: "Airline",
                table: "UserFlights");

            migrationBuilder.DropColumn(
                name: "ArrivalTime",
                table: "UserFlights");

            migrationBuilder.DropColumn(
                name: "Currency",
                table: "UserFlights");

            migrationBuilder.DropColumn(
                name: "DepartureDate",
                table: "UserFlights");

            migrationBuilder.DropColumn(
                name: "DepartureTime",
                table: "UserFlights");

            migrationBuilder.DropColumn(
                name: "FlightNumber",
                table: "UserFlights");

            migrationBuilder.DropColumn(
                name: "Price",
                table: "UserFlights");
        }
    }
}
